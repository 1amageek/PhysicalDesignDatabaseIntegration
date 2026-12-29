# PhysicalDesignDatabaseIntegration

Host-only DesignDatabase integration for floorplan, placement, CTS, routing, power,
physical ECO, and exact logical/library/PDK lineage.

## Responsibility

| This package owns | This package does not own |
|---|---|
| `PhysicalDesignDatabaseSchema`: canonical physical state, validation, and paging | Physical-design algorithms or external OpenROAD execution |
| `PhysicalDesignDatabaseRuntimeAdapter`: exact-base import planning and bounded snapshots | Workspace/provider selection |
| Exact logic, standard-cell, and semantic PDK compatibility checks | DRC/LVS/PEX/timing evidence or qualification |
| Stale-binding rejection before candidate publication | Approval, promotion, or release policy |

Execution reports remain evidence and do not replace canonical physical state.

## Verification

```bash
swift build --build-tests -j 4 \
  -Xswiftc -Xfrontend -Xswiftc -disable-round-trip-debug-types
```
