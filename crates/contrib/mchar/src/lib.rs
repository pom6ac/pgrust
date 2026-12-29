//! Minimal 1C string types. See docs/1c-reference-oracle.md.
mod funcs;

fn lookup(symbol: &str) -> Option<types_fmgr::PGFunction> {
    use funcs::*;
    Some(match symbol {
        "mchartypmod_in" => mchartypmod_in,
        "mchartypmod_out" => mchartypmod_out,
        "mchar_in" => mchar_in,
        "mvarchar_in" => mvarchar_in,
        "mchar_out" | "mvarchar_out" => output,
        "mchar_recv" => mchar_recv,
        "mvarchar_recv" => mvarchar_recv,
        "mchar_send" | "mvarchar_send" => send,
        "mchar" => mchar,
        "mvarchar" => mvarchar,
        "mchar_length" | "mvarchar_length" => length,
        "mvarchar_substring" => mvarchar_substring,
        "mvarchar_icase_cmp" => mvarchar_icase_cmp,
        "mvarchar_icase_lt" => mvarchar_icase_lt,
        "mvarchar_icase_le" => mvarchar_icase_le,
        "mvarchar_icase_eq" => mvarchar_icase_eq,
        "mvarchar_icase_ge" => mvarchar_icase_ge,
        "mvarchar_icase_gt" => mvarchar_icase_gt,
        "mvarchar_like" => mvarchar_like,
        "mvarchar_like_escape" => mvarchar_like_escape,
        "mvarchar_notlike" => mvarchar_notlike,
        _ => return None,
    })
}

pub fn init_seams() {
    dfmgr::register_builtin_library(dfmgr::BuiltinLibraryEntry {
        name: "mchar",
        lookup,
        pg_init: None,
    });
}

#[cfg(test)]
mod tests;
