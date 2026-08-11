# PhysicalDesignDatabaseIntegration

Host-only persistence integration for floorplan, placement, CTS, route, power, and
physical ECO state.

| Product | Responsibility |
|---|---|
| `PhysicalDesignDatabaseSchema` | Canonical physical state and exact dependency bindings |
| `PhysicalDesignDatabaseRuntimeAdapter` | Candidate planning, immutable registration, and bounded snapshot projection |

Physical analysis and signoff results remain evidence. The adapter preserves bindings to
the exact logic, PDK, and standard-cell roots and rejects stale imports before candidate
publication.

## Verification

```bash
swift build --build-tests -j 4 \
  -Xswiftc -Xfrontend -Xswiftc -disable-round-trip-debug-types
```
