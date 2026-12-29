//! Both varlena payloads are complete UTF-16LE units, including any fixed
//! padding. This keeps embedded NULs and unpaired surrogates intact through
//! TOAST and SEND. Only cstring output stops at NUL and replaces surrogates.
use datum::{Datum, Varlena};
use mcx::Mcx;
use std::cmp::Ordering;
use types_error::{
    PgError, PgResult, ERRCODE_CHARACTER_NOT_IN_REPERTOIRE, ERRCODE_INVALID_ESCAPE_SEQUENCE,
    ERRCODE_INVALID_PARAMETER_VALUE, ERRCODE_SUBSTRING_ERROR,
};
use types_fmgr::{cstring_result, varlena_result, FmgrInfo, FunctionCallInfoBaseData as Fcinfo};

#[derive(Clone, Copy, PartialEq)]
enum Kind {
    Fixed,
    Varying,
}
use Kind::{Fixed, Varying};

fn units(bytes: &[u8]) -> impl Iterator<Item = u16> + '_ {
    bytes
        .chunks_exact(2)
        .map(|p| u16::from_le_bytes([p[0], p[1]]))
}

fn trim(mut bytes: &[u8]) -> &[u8] {
    while let Some(rest) = bytes.strip_suffix(b" \0") {
        bytes = rest;
    }
    bytes
}

fn char_count(bytes: &[u8]) -> usize {
    char::decode_utf16(units(bytes)).count()
}

fn value<'m>(
    mcx: Mcx<'m>,
    bytes: &[u8],
    kind: Kind,
    typmod: i32,
    truncate: bool,
) -> PgResult<Varlena<'m>> {
    // RECEIVE consumes the entire buffer, but ignores a final half unit.
    let mut data = &bytes[..bytes.len() & !1];
    let mut spaces = 0;
    if typmod > 0 {
        let n = typmod as usize;
        let count = char_count(data);
        if count > n {
            if kind == Varying && !truncate {
                return Err(
                    PgError::error(format!("value too long for type mvarchar({n})")).into(),
                );
            }
            // In 2.2.2 mvarchar_strip passes the character count as the
            // UTF-16 unit limit to U16_FWD_N. A cut can leave a high surrogate.
            let limit = if kind == Varying {
                &data[..2 * count]
            } else {
                data
            };
            let end: usize = char::decode_utf16(units(limit))
                .take(n)
                .map(|c| c.map_or(1, char::len_utf16))
                .sum();
            data = &data[..2 * end];
        } else if kind == Fixed {
            spaces = n - count;
        }
    } else if kind == Fixed {
        data = trim(data);
    }
    let mut image = varlena::image_with_header(mcx, data.len() + 2 * spaces)?;
    image.extend_from_slice(data);
    for _ in 0..spaces {
        image.extend_from_slice(b" \0");
    }
    Ok(Varlena::from_image(image))
}

fn arg(fc: &Fcinfo, i: usize) -> PgResult<&[u8]> {
    // SAFETY: all callers are strict and pass a live string datum.
    Ok(unsafe { fc.arg_varlena_packed(i)? }.data())
}

pub fn mchartypmod_in(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    // SAFETY: strict typmod input receives the parser's cstring[].
    let arr = unsafe { fc.arg_varlena_packed(0)? };
    let mods = arrayfuncs::array_get_integer_typmods(fc.result_mcx(), arr.image())?;
    if mods.len() != 1 || mods[0] < 1 {
        return Err(PgError::error("expected one positive length")
            .with_sqlstate(ERRCODE_INVALID_PARAMETER_VALUE)
            .into());
    }
    Ok(Datum::from_i32(mods[0]))
}

pub fn mchartypmod_out(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    let n = fc.arg_i32(0);
    let s = if n > 0 {
        format!("({n})")
    } else {
        String::new()
    };
    Ok(cstring_result(varlena::text_to_cstring(
        fc.result_mcx(),
        s.as_bytes(),
    )?))
}

fn input(fc: &Fcinfo, kind: Kind) -> PgResult<Datum> {
    // SAFETY: strict type input receives a NUL-terminated cstring.
    let s = unsafe { fc.arg_cstring(0) }.to_str().map_err(|_| {
        PgError::error("invalid UTF8 string").with_sqlstate(ERRCODE_CHARACTER_NOT_IN_REPERTOIRE)
    })?;
    let mcx = fc.result_mcx();
    let mut bytes = mcx::vec_with_capacity_in(mcx, 2 * s.encode_utf16().count())?;
    for unit in s.encode_utf16() {
        bytes.extend_from_slice(&unit.to_le_bytes());
    }
    Ok(varlena_result(value(
        mcx,
        &bytes,
        kind,
        fc.arg_i32(2),
        false,
    )?))
}

pub fn mchar_in(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    input(fc, Fixed)
}

pub fn mvarchar_in(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    input(fc, Varying)
}

fn decoded(bytes: &[u8]) -> impl Iterator<Item = char> + '_ {
    char::decode_utf16(units(bytes)).map(|c| c.unwrap_or(char::REPLACEMENT_CHARACTER))
}

pub fn output(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    let text: String = decoded(arg(fc, 0)?).take_while(|&c| c != '\0').collect();
    Ok(cstring_result(varlena::text_to_cstring(
        fc.result_mcx(),
        text.as_bytes(),
    )?))
}

fn receive(fc: &Fcinfo, kind: Kind) -> PgResult<Datum> {
    // SAFETY: RECEIVE's first argument is the live StringInfo for this field.
    let buf = unsafe { fc.arg_stringinfo(0) };
    let len = buf.len().saturating_sub(buf.cursor);
    let data = pqformat::pq_getmsgbytes(buf, len)?;
    Ok(varlena_result(value(
        fc.result_mcx(),
        data,
        kind,
        fc.arg_i32(2),
        true,
    )?))
}

pub fn mchar_recv(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    receive(fc, Fixed)
}

pub fn mvarchar_recv(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    receive(fc, Varying)
}

pub fn send(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    let mut buf = pqformat::pq_begintypsend(fc.result_mcx())?;
    pqformat::pq_sendbytes(&mut buf, arg(fc, 0)?)?;
    Ok(varlena_result(pqformat::pq_endtypsend(buf)))
}

pub fn mchar(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    Ok(varlena_result(value(
        fc.result_mcx(),
        arg(fc, 0)?,
        Fixed,
        fc.arg_i32(1),
        true,
    )?))
}

pub fn mvarchar(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    Ok(varlena_result(value(
        fc.result_mcx(),
        arg(fc, 0)?,
        Varying,
        fc.arg_i32(1),
        fc.arg_bool(2),
    )?))
}

pub fn length(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    Ok(Datum::from_i32(char_count(trim(arg(fc, 0)?)) as i32))
}

pub fn mvarchar_substring(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    let data = arg(fc, 0)?;
    // 2.2.2 tests the zero-based end for signed overflow. Positions before
    // the first character consume part of the requested length.
    let start = fc.arg_i32(1).wrapping_sub(1);
    let len = fc.arg_i32(2);
    let Some(end) = start.checked_add(len).filter(|_| len >= 0) else {
        return Err(PgError::error("negative substring length not allowed")
            .with_sqlstate(ERRCODE_SUBSTRING_ERROR)
            .into());
    };
    // Count characters, but copy the original units (even lone surrogates).
    let mut widths = char::decode_utf16(units(data)).map(|c| 2 * c.map_or(1, char::len_utf16));
    let start = start.max(0) as usize;
    let from: usize = widths.by_ref().take(start).sum();
    let size: usize = widths.take(end.max(0) as usize - start).sum();
    Ok(varlena_result(value(
        fc.result_mcx(),
        &data[from..from + size],
        Varying,
        -1,
        false,
    )?))
}

// Minimum for Config keys and Params.FileName. Unicode lowercase ordering
// covers the M1 names, without attempting the full 1C ICU collation.
fn folded(data: &[u8]) -> String {
    decoded(data).flat_map(char::to_lowercase).collect()
}

fn compare(fc: &Fcinfo) -> PgResult<Ordering> {
    Ok(folded(trim(arg(fc, 0)?)).cmp(&folded(trim(arg(fc, 1)?))))
}

pub fn mvarchar_icase_cmp(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    Ok(Datum::from_i32(compare(fc)? as i32))
}

pub fn mvarchar_icase_lt(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    Ok(Datum::from_bool(compare(fc)?.is_lt()))
}
pub fn mvarchar_icase_le(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    Ok(Datum::from_bool(compare(fc)?.is_le()))
}
pub fn mvarchar_icase_eq(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    Ok(Datum::from_bool(compare(fc)?.is_eq()))
}
pub fn mvarchar_icase_ge(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    Ok(Datum::from_bool(compare(fc)?.is_ge()))
}
pub fn mvarchar_icase_gt(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    Ok(Datum::from_bool(compare(fc)?.is_gt()))
}

pub fn mvarchar_like(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    let text = folded(arg(fc, 0)?);
    let pattern = folded(arg(fc, 1)?);
    Ok(Datum::from_bool(
        adt_like::utf8_match_text(text.as_bytes(), pattern.as_bytes(), None)?
            == adt_like::LIKE_TRUE,
    ))
}

pub fn mvarchar_notlike(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    Ok(Datum::from_bool(!mvarchar_like(None, fc)?.as_bool()))
}

pub fn mvarchar_like_escape(_: Option<&mut FmgrInfo>, fc: &mut Fcinfo) -> PgResult<Datum> {
    let pattern = arg(fc, 0)?;
    let mut escape = char::decode_utf16(units(arg(fc, 1)?));
    let marker = escape.next();
    if escape.next().is_some() {
        return Err(PgError::error("invalid escape string")
            .with_sqlstate(ERRCODE_INVALID_ESCAPE_SEQUENCE)
            .with_hint("Escape string must be empty or one character.")
            .into());
    }
    if marker == Some(Ok('\\')) {
        return Ok(varlena_result(value(
            fc.result_mcx(),
            pattern,
            Varying,
            -1,
            false,
        )?));
    }

    // Compare the marker case-insensitively as in mvarchar_like, but copy
    // original UTF-16 units, including unpaired surrogates, into the result.
    let mut image = varlena::image_with_header(fc.result_mcx(), 2 * pattern.len())?;
    let mut escaped = false;
    let mut rest = pattern;
    for ch in char::decode_utf16(units(pattern)) {
        let (raw, tail) = rest.split_at(2 * ch.as_ref().map_or(1, |c| c.len_utf16()));
        rest = tail;
        let matches = match (&ch, &marker) {
            (Ok(c), Some(Ok(m))) => c.to_lowercase().eq(m.to_lowercase()),
            _ => Some(&ch) == marker.as_ref(),
        };
        if !escaped && matches {
            image.extend_from_slice(b"\\\0");
            escaped = true;
        } else {
            if !escaped && ch == Ok('\\') {
                image.extend_from_slice(b"\\\0");
            }
            image.extend_from_slice(raw);
            escaped = false;
        }
    }
    Ok(varlena_result(Varlena::from_image(image)))
}
