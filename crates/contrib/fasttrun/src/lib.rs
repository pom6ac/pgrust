//! 1C fasttrun 2.0. Even a transaction abort leaves the table empty.
use datum::Datum;
use types_error::{PgError, PgResult};
use types_fmgr::{FmgrInfo, FunctionCallInfoBaseData, PGFunction};
use types_nodes::parsenodes::{VacuumRelation, VacuumStmt};
use types_nodes::{Node, NodeList};
use types_rel::{AccessExclusiveLock, NoLock, RELKIND_RELATION};

fn fasttruncate(_: Option<&mut FmgrInfo>, fc: &mut FunctionCallInfoBaseData) -> PgResult<Datum> {
    let mcx = fc.result_mcx();
    // SAFETY: fasttruncate is strict and takes one text argument.
    let name = unsafe { fc.arg_varlena_packed(0)? };
    let names = varlena::textToQualifiedNameList(mcx, name.data())?;
    let parts: Vec<&[u8]> = names.iter().map(|n| n.as_slice()).collect();
    let oid = catalog_namespace::RangeVarGetRelidFromNameBytes(&parts, AccessExclusiveLock, false)?;

    // Check the locked object, including non-table kinds, before any write.
    let rel = relation::relation_open(mcx, oid, NoLock)?;
    if rel.rd_rel.relkind != RELKIND_RELATION {
        return Err(PgError::error("Relation isn't a ordinary table").into());
    }
    if !catalog_namespace::isTempNamespace(rel.rd_rel.relnamespace) {
        return Err(PgError::error("Relation isn't a temporary table").into());
    }

    catalog_heap::heap_truncate(mcx, &[oid])?;
    let analyze = rel.rd_rel.relpages > 0 || rel.rd_rel.reltuples > 0.0;
    rel.close(AccessExclusiveLock)?;

    if analyze {
        // Use the in-transaction ANALYZE path. The locked OID pins the
        // target even if a different object is visible by name.
        let target = Node::mk(
            mcx,
            VacuumRelation {
                relation: None,
                oid,
                va_cols: NodeList::nil(),
            },
        )?;
        let stmt = mcx::alloc_leak_in(
            mcx,
            VacuumStmt {
                options: NodeList::nil(),
                rels: NodeList::make1(mcx, target)?,
                is_vacuumcmd: false,
            },
        )?;
        commands_analyze::ExecVacuum(mcx, stmt, "", false)?;
    }
    Ok(Datum::from_usize(0))
}

pub fn init_seams() {
    dfmgr::register_builtin_library(dfmgr::BuiltinLibraryEntry {
        name: "fasttrun",
        lookup: |symbol| (symbol == "fasttruncate").then_some(fasttruncate as PGFunction),
        pg_init: None,
    });
}
