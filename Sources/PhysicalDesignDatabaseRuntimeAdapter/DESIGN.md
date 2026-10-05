# PhysicalDesignDatabaseRuntimeAdapter

## Purpose and Scope

Parent: [package](../../DESIGN.md). No children. This host-only module validates
canonical physical mutations against exact dependency roots and materializes
authenticated facet pages using fixed database public APIs.

## Responsibilities and Boundaries

The adapter owns exact dependency admission and prepared mutation restoration.
Canonical payload meaning belongs to the schema and native domain. Storage,
revision lifetime, publication CAS and retention belong to DesignDatabase.

## Related Designs

| Design | Relationship | Contract Used | Cautions |
|---|---|---|---|
| [Package](../../DESIGN.md) | parent | Host composition | No portable dependency inversion |
| [Schema](../PhysicalDesignDatabaseSchema/DESIGN.md) | depends on | Validated canonical codec and pages | No fabricated geometry |
| [DesignDatabase](../../../DesignDatabase/DESIGN.md) | depends on | Mutation validation, reads and restoration | Fixed public APIs only |

## Architecture

```text
canonical segment -> schema admission -> exact base roots / dependency reads
    -> physical layer/master admission -> authenticated immutable pages
```

## Contracts and Invariants

- Base revision and each logical/PDK/library root must exactly match the payload.
- Used layers include actual top-port layers, route/via/fill/power layers and
  implementation tracks/clock constraints. Unknown layers fail with
  PHYSICAL_PDK_LAYER_MISSING. Masters resolve in the exact library state.
- Restoration verifies capsule identity, expected writes and facet digest before
  producing prepared mutation pages. Failure publishes no partial state.

## State, Ownership, and Lifecycle

The adapter is an immutable Sendable value. Validation and dependency reads are
invocation-local; read budgets and database lease lifetime belong to the runtime.

## Failure, Concurrency, and Constraints

Typed runtime adapter errors preserve invalid payload, dependency/root/semantic
validation failure and read budget exhaustion. No new mutable state or backend
exception is introduced by top-port layer admission.

## Verification and Change Impact

[Schema tests](../../Tests/PhysicalDesignDatabaseIntegrationTests/PhysicalDatabaseSchemaTests.swift)
exercise canonical port admission and authenticated page bytes. Composed runtime
publication proof belongs to the system task. Changes affect canonical mutation
admission; database storage identity and transaction APIs remain unchanged.
