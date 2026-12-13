# PhysicalDesignDatabaseRuntimeAdapter

## Purpose and Scope

Parent: [package](../../DESIGN.md). No children. This host-only module validates
canonical physical mutations against exact dependency roots, materializes
authenticated facet pages and reads exact snapshots using fixed public APIs.

## Responsibilities and Boundaries

The adapter owns exact dependency admission and prepared mutation restoration.
Canonical payload meaning belongs to the schema and native domain. Storage,
revision lifetime, publication CAS and retention belong to DesignDatabase.

## Related Designs

| Design | Relationship | Contract Used | Cautions |
|---|---|---|---|
| [Package](../../DESIGN.md) | parent | Host composition | No portable dependency inversion |
| [Schema](../PhysicalDesignDatabaseSchema/DESIGN.md) | depends on | Validated canonical codec and pages | No fabricated geometry |
| [DesignDatabase](../../../../Foundation/DesignDatabase/DESIGN.md) | depends on | Mutation validation, reads and restoration | Fixed public APIs only |

## Architecture

```text
canonical segment -> schema admission -> exact base roots / dependency reads
    -> physical layer/master admission -> authenticated immutable pages
exact snapshot -> live Runtime scope -> absence or bounded scan
    -> complete metadata/byte/root/codec checks -> state + source invalidation
```

## Contracts and Invariants

- Base revision and each logical/PDK/library root must exactly match the payload.
- Used layers include actual top-port layers, route/via/fill/power layers and
  implementation tracks/clock constraints. Unknown layers fail with
  PHYSICAL_PDK_LAYER_MISSING. Masters resolve in the exact library state.
- Restoration verifies capsule identity, expected writes and facet digest before
  producing prepared mutation pages. Failure publishes no partial state.

Facet absence is decided inside the public Runtime live-read scope, so closed
snapshots refuse absent facets. New snapshot admission reauthorizes read; no
immediate revocation of already open snapshots is added. The caller budget bounds
pages, scan size and document bytes. Default bytes preserve 4,096 canonical 64-KiB
pages, with caller-selected positive representable limits. Declared and cumulative
returned payload bytes are admitted before page retention or buffer reservation.
Complete metadata, contiguous ordinals, actual bytes, root and canonical validation
remain required. Explicit source invalidation retains the physical data without
latest-root substitution. Optional metrics/status/rule IDs and snapshot schema 2
follow the [schema owner](../PhysicalDesignDatabaseSchema/DESIGN.md); request schema
7 is external and is never invented as database authority.

## Runtime Flows
Public compile/submit checks exact roots, reads canonical PDK/library values,
checks inherited PDK content compatibility and layer/master membership, then
publishes immutable pages. Snapshot reading owns its live scope through complete
assembly and uses immutable facet roots to report explicit invalidation.

## State, Ownership, and Lifecycle

The adapter, readers and budgets are immutable Sendable values. Pages, byte
counters and the assembly buffer are invocation-local; Runtime owns leases and
caller owns snapshot/provider close. Test container/read policy are actor-owned;
async cleanup precedes removal of the unique SQLite directory. Framework row
decoding occurs before returned-page admission, so private allocation is not claimed.

## Failure, Concurrency, and Constraints

Typed runtime adapter errors preserve invalid payload, dependency/root/semantic
validation failure and read budget exhaustion. No new mutable state or backend
exception is introduced by top-port layer admission. This is a host-only module;
Native SQLite evidence does not qualify WASM/Embedded, NativeDRC, actual-cell proof
or manufacturing processes.

## Verification and Change Impact

[Schema tests](../../Tests/PhysicalDesignDatabaseIntegrationTests/PhysicalDatabaseSchemaTests.swift)
exercise canonical port/process/route admission and canonical page projection.
[Runtime tests](../../Tests/PhysicalDesignDatabaseIntegrationTests/PhysicalDatabaseRuntimeTests.swift)
own actual public SQLite closed absence, genuine lower facet publication, exact
root/revision and transitive PDK compatibility, layer/master refusal, bounded
byte/integrity checks, exact optional ratios/status/rule IDs and nested snapshot
schema 2, each source invalidation, current own claim, retained exact
reopening and revoked new snapshot admission. Fixture framework security is
disabled; it does not qualify production policy. Changes require Host/Release
exact-consumer checks. Database storage identities/APIs and native laws remain owned
by their lower contracts.
