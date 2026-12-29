use crate::lookup;
use datum::{varlena::VarlenaRef, Datum};
use mcx::{Mcx, MemoryContext};
use std::ffi::{CStr, CString};
use types_fmgr::{direct_function_call1_coll_in as call1, direct_function_call3_coll_in as call3};

fn receive(mcx: Mcx<'_>, name: &str, data: &[u8]) -> Datum {
    let mut buf = pqformat::pq_begintypsend(mcx).unwrap();
    buf.cursor = buf.len(); // exercise a nonzero offset
    buf.append_bytes(data).unwrap();
    let result = call3(
        lookup(&format!("{name}_recv")).unwrap(),
        0,
        mcx,
        Datum::from_usize(&mut buf as *mut _ as usize),
        Datum::default(),
        Datum::from_i32(-1),
    )
    .unwrap();
    assert_eq!(buf.cursor, buf.len());
    result
}

fn check(mcx: Mcx<'_>, name: &str, v: Datum, expected: &[u8], text: &str) {
    let send = lookup(&format!("{name}_send")).unwrap();
    let out = lookup(&format!("{name}_out")).unwrap();
    let wire = call1(send, 0, mcx, v).unwrap();
    let cstr = call1(out, 0, mcx, v).unwrap();
    // SAFETY: SEND returns a 4-byte-header bytea and OUT a terminated cstring,
    // both owned by the still-live test context.
    unsafe {
        assert_eq!(
            VarlenaRef::from_ptr(wire.as_usize() as *const u8).data(),
            expected
        );
        assert_eq!(
            CStr::from_ptr(cstr.as_usize() as *const _).to_bytes(),
            text.as_bytes()
        );
    }
}

#[test]
fn binary_edge_cases() {
    let ctx = MemoryContext::new("mchar binary");
    let mcx = ctx.mcx();
    for name in ["mchar", "mvarchar"] {
        for (input, expected, text) in [
            (&b"x"[..], &b""[..], ""),
            (b"x\0y", b"x\0", "x"),
            (b"\x3d\xd8", b"\x3d\xd8", "�"),
            (b"\x00\xde", b"\x00\xde", "�"),
            (b"x\0\0\0y\0", b"x\0\0\0y\0", "x"),
        ] {
            check(mcx, name, receive(mcx, name, input), expected, text);
        }
    }
}

#[test]
fn escape_preserves_utf16_units() {
    use types_fmgr::direct_function_call2_coll_in as call2;
    let ctx = MemoryContext::new("mvarchar like_escape");
    let mcx = ctx.mcx();
    let pattern = receive(mcx, "mvarchar", b"~\0%\0\0\0\x3d\xd8\\\0");
    let marker = receive(mcx, "mvarchar", b"~\0");
    let result = call2(
        lookup("mvarchar_like_escape").unwrap(),
        0,
        mcx,
        pattern,
        marker,
    )
    .unwrap();
    check(
        mcx,
        "mvarchar",
        result,
        b"\\\0%\0\0\0\x3d\xd8\\\0\\\0",
        "\\%",
    );
}

#[test]
fn oracle_mvarchar_substring() {
    let ctx = MemoryContext::new("mvarchar substring");
    let mcx = ctx.mcx();
    let bytes = |s: &str| {
        s.encode_utf16()
            .flat_map(u16::to_le_bytes)
            .collect::<Vec<_>>()
    };
    let input = receive(mcx, "mvarchar", &bytes("a🙂в  "));
    let substr = |start, len| {
        call3(
            lookup("mvarchar_substring").unwrap(),
            0,
            mcx,
            input,
            Datum::from_i32(start),
            Datum::from_i32(len),
        )
    };
    for (start, len, expected) in [
        (1, 34, "a🙂в  "),
        (2, 1, "🙂"),
        (3, 2, "в "),
        (4, 5, "  "),
        (0, 2, "a"),
        (-2, 4, "a"),
        (-3, 1, ""),
        (1, 0, ""),
        (6, 2, ""),
        (1, i32::MAX, "a🙂в  "),
    ] {
        let out = substr(start, len).unwrap();
        check(mcx, "mvarchar", out, &bytes(expected), expected);
    }
    for (start, len) in [(2, -1), (2, i32::MAX), (i32::MIN, 1)] {
        let err = substr(start, len).unwrap_err();
        assert_eq!(err.sqlstate(), types_error::ERRCODE_SUBSTRING_ERROR);
    }
}

#[test]
fn null_is_handled_by_strict_dispatch() {
    // NULL never enters a strict callback. The wire probe also checks the
    // -1 field length for both types with no width and widths 2 and 256.
    let sql = include_str!("../extension/mchar--2.2.2.sql");
    for name in ["mchar", "mvarchar"] {
        for suffix in ["_in", "_out", "_recv", "_send", ""] {
            let prefix = format!("CREATE FUNCTION {name}{suffix}(");
            let ddl = sql
                .split_once(&prefix)
                .unwrap()
                .1
                .split(';')
                .next()
                .unwrap();
            assert!(ddl.contains("STRICT"), "{prefix}");
        }
    }
}

#[test]
fn oracle_casts() {
    // docs/1c-reference-oracle.md, send.tsv. Shared prefixes and padding
    // are expanded below to keep the 256-character cases readable.
    let a254 = "a".repeat(254);
    let a255 = "a".repeat(255);
    let h254 = "6100".repeat(254);
    let h255 = "6100".repeat(255);
    for (n, input, fixed, varying, length) in [
        (-1, "", "", "", 0),
        (-1, " ", "", "2000", 0),
        (-1, "x", "7800", "7800", 1),
        (-1, "x ", "7800", "78002000", 1),
        (-1, "x  ", "7800", "780020002000", 1),
        (-1, "a", "6100", "6100", 1),
        (-1, "A", "4100", "4100", 1),
        (-1, "Я", "2f04", "2f04", 1),
        (-1, "я", "4f04", "4f04", 1),
        (-1, "е", "3504", "3504", 1),
        (-1, "ё", "5104", "5104", 1),
        (-1, "Ё", "0104", "0104", 1),
        (-1, "😀", "3dd800de", "3dd800de", 1),
        (
            -1,
            "Привет",
            "1f0440043804320435044204",
            "1f0440043804320435044204",
            6,
        ),
        (
            -1,
            "😀😀x",
            "3dd800de3dd800de7800",
            "3dd800de3dd800de7800",
            3,
        ),
        (-1, "x\t", "78000900", "78000900", 2),
        (-1, "x\u{a0}", "7800a000", "7800a000", 2),
        (-1, "ab", "61006200", "61006200", 2),
        (-1, "abc", "610062006300", "610062006300", 3),
        (-1, "ab ", "61006200", "610062002000", 2),
        (-1, "a😀", "61003dd800de", "61003dd800de", 2),
        (-1, "a😀c", "61003dd800de6300", "61003dd800de6300", 3),
        (-1, "😀😀", "3dd800de3dd800de", "3dd800de3dd800de", 2),
        (
            -1,
            &format!("{a255}"),
            &format!("{h255}"),
            &format!("{h255}"),
            255,
        ),
        (
            -1,
            &format!("{a255}b"),
            &format!("{h255}6200"),
            &format!("{h255}6200"),
            256,
        ),
        (
            -1,
            &format!("{a255}bc"),
            &format!("{h255}62006300"),
            &format!("{h255}62006300"),
            257,
        ),
        (
            -1,
            &format!("{a255}b "),
            &format!("{h255}6200"),
            &format!("{h255}62002000"),
            256,
        ),
        (
            -1,
            &format!("{a255}😀"),
            &format!("{h255}3dd800de"),
            &format!("{h255}3dd800de"),
            256,
        ),
        (
            -1,
            &format!("{a255}😀c"),
            &format!("{h255}3dd800de6300"),
            &format!("{h255}3dd800de6300"),
            257,
        ),
        (
            -1,
            &format!("{a254}😀😀"),
            &format!("{h254}3dd800de3dd800de"),
            &format!("{h254}3dd800de3dd800de"),
            256,
        ),
        (
            -1,
            &format!("{a254}😀😀x"),
            &format!("{h254}3dd800de3dd800de7800"),
            &format!("{h254}3dd800de3dd800de7800"),
            257,
        ),
        (2, "", "20002000", "", 0),
        (2, " ", "20002000", "2000", 0),
        (2, "x", "78002000", "7800", 1),
        (2, "x ", "78002000", "78002000", 1),
        (2, "x  ", "78002000", "78002000", 1),
        (2, "a", "61002000", "6100", 1),
        (2, "A", "41002000", "4100", 1),
        (2, "Я", "2f042000", "2f04", 1),
        (2, "я", "4f042000", "4f04", 1),
        (2, "е", "35042000", "3504", 1),
        (2, "ё", "51042000", "5104", 1),
        (2, "Ё", "01042000", "0104", 1),
        (2, "😀", "3dd800de2000", "3dd800de", 1),
        (2, "Привет", "1f044004", "1f044004", 2),
        (2, "😀😀x", "3dd800de3dd800de", "3dd800de3dd8", 2),
        (2, "x\t", "78000900", "78000900", 2),
        (2, "x\u{a0}", "7800a000", "7800a000", 2),
        (2, "ab", "61006200", "61006200", 2),
        (2, "abc", "61006200", "61006200", 2),
        (2, "ab ", "61006200", "61006200", 2),
        (2, "a😀", "61003dd800de", "61003dd800de", 2),
        (2, "a😀c", "61003dd800de", "61003dd800de", 2),
        (2, "😀😀", "3dd800de3dd800de", "3dd800de3dd800de", 2),
        (256, "", &format!("{}", "2000".repeat(256)), "", 0),
        (256, " ", &format!("{}", "2000".repeat(256)), "2000", 0),
        (256, "x", &format!("7800{}", "2000".repeat(255)), "7800", 1),
        (
            256,
            "x ",
            &format!("7800{}", "2000".repeat(255)),
            "78002000",
            1,
        ),
        (
            256,
            "x  ",
            &format!("7800{}", "2000".repeat(255)),
            "780020002000",
            1,
        ),
        (256, "a", &format!("6100{}", "2000".repeat(255)), "6100", 1),
        (256, "A", &format!("4100{}", "2000".repeat(255)), "4100", 1),
        (256, "Я", &format!("2f04{}", "2000".repeat(255)), "2f04", 1),
        (256, "я", &format!("4f04{}", "2000".repeat(255)), "4f04", 1),
        (256, "е", &format!("3504{}", "2000".repeat(255)), "3504", 1),
        (256, "ё", &format!("5104{}", "2000".repeat(255)), "5104", 1),
        (256, "Ё", &format!("0104{}", "2000".repeat(255)), "0104", 1),
        (
            256,
            "😀",
            &format!("3dd800de{}", "2000".repeat(255)),
            "3dd800de",
            1,
        ),
        (
            256,
            "Привет",
            &format!("1f0440043804320435044204{}", "2000".repeat(250)),
            "1f0440043804320435044204",
            6,
        ),
        (
            256,
            "😀😀x",
            &format!("3dd800de3dd800de7800{}", "2000".repeat(253)),
            "3dd800de3dd800de7800",
            3,
        ),
        (
            256,
            "x\t",
            &format!("78000900{}", "2000".repeat(254)),
            "78000900",
            2,
        ),
        (
            256,
            "x\u{a0}",
            &format!("7800a000{}", "2000".repeat(254)),
            "7800a000",
            2,
        ),
        (
            256,
            &format!("{a255}"),
            &format!("{h255}2000"),
            &format!("{h255}"),
            255,
        ),
        (
            256,
            &format!("{a255}b"),
            &format!("{h255}6200"),
            &format!("{h255}6200"),
            256,
        ),
        (
            256,
            &format!("{a255}bc"),
            &format!("{h255}6200"),
            &format!("{h255}6200"),
            256,
        ),
        (
            256,
            &format!("{a255}b "),
            &format!("{h255}6200"),
            &format!("{h255}6200"),
            256,
        ),
        (
            256,
            &format!("{a255}😀"),
            &format!("{h255}3dd800de"),
            &format!("{h255}3dd800de"),
            256,
        ),
        (
            256,
            &format!("{a255}😀c"),
            &format!("{h255}3dd800de"),
            &format!("{h255}3dd800de"),
            256,
        ),
        (
            256,
            &format!("{a254}😀😀"),
            &format!("{h254}3dd800de3dd800de"),
            &format!("{h254}3dd800de3dd800de"),
            256,
        ),
        (
            256,
            &format!("{a254}😀😀x"),
            &format!("{h254}3dd800de3dd800de"),
            &format!("{h254}3dd800de3dd8"),
            256,
        ),
        (3, "x", "780020002000", "7800", 1),
    ] {
        let ctx = MemoryContext::new("mchar oracle");
        let mcx = ctx.mcx();
        let cstr = CString::new(input).unwrap();
        for (name, hex) in [("mchar", fixed), ("mvarchar", varying)] {
            let expected: Vec<_> = (0..hex.len())
                .step_by(2)
                .map(|i| u8::from_str_radix(&hex[i..i + 2], 16).unwrap())
                .collect();
            let utf16: Vec<_> = expected
                .chunks_exact(2)
                .map(|u| u16::from_le_bytes([u[0], u[1]]))
                .collect();
            let text = String::from_utf16_lossy(&utf16);
            let from_text = call3(
                lookup(&format!("{name}_in")).unwrap(),
                0,
                mcx,
                Datum::from_usize(cstr.as_ptr() as usize),
                Datum::default(),
                Datum::from_i32(-1),
            )
            .unwrap();
            for param in [from_text, receive(mcx, name, &expected)] {
                let v = call3(
                    lookup(name).unwrap(),
                    0,
                    mcx,
                    param,
                    Datum::from_i32(n),
                    Datum::from_bool(true),
                )
                .unwrap();
                check(mcx, name, v, &expected, &text);
                let len = lookup(&format!("{name}_length")).unwrap();
                assert_eq!(call1(len, 0, mcx, v).unwrap().as_i32(), length);
            }
        }
    }
}
