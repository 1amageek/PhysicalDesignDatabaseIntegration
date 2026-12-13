# PhysicalDesignDatabaseSchema

## Purpose and Scope

Parent: [PhysicalDesignDatabaseIntegration](../../DESIGN.md). This module owns
canonical physical values, their deterministic encoding and immutable facet-page
projection. It does not execute physical design or load artifacts.

## Responsibilities and Boundaries

Canonicalization changes ordering only. Every native snapshot value, including
`processManifest` and `processAssets`, is retained. These are immutable
ArtifactReference values, not URLs or availability records. Native snapshot
validation remains the authority for complete manifest/asset pairing and geometry.
Placement, routing and repair proof arrays remain external execution evidence;
canonicalization retains them until explicit schema validation rejects them.

## Related Designs

| Design | Relationship | Contract Used | Cautions |
|---|---|---|---|
| [Package](../../DESIGN.md) | parent | Host integration boundary | Runtime storage is separate |
| [PhysicalDesignCore](../../../../Products/PhysicalDesignEngine/Sources/PhysicalDesignCore/DESIGN.md) | depends on | Snapshot constructor and validation | Preserve all constructor fields |

## Architecture

```text
public state init -> order collections -> validate source bindings / snapshot
public codec encode/decode -> validate -> deterministic JSON
canonical document -> validated bytes -> content digest / ordered immutable pages
```

## Contracts and Invariants

- Valid source references survive public initialization, codec round-trip and page
  projection exactly, including asset keys and complete ArtifactReference values.
- Partial manifest/asset pairing and empty asset keys are rejected as invalid
  snapshots. Ordering cannot erase an invalid source before validation.
- Placement/routing/repair proofs are rejected with
  `executionEvidenceMustRemainExternal`; they are never silently stripped.
- References affect canonical bytes and facet root identity. Sorting does not
  substitute execution inputs, infer source roles or qualify source geometry.
- Synthesized decoding is followed by schema validation; noncanonical order or
  encoding remains explicitly rejected.

## State, Ownership, and Lifecycle

State and snapshots are Sendable values. Construction owns an invocation-local
ordered copy. Codec and page projection retain immutable payload bytes; no shared
mutable owner, artifact read or asynchronous resource is introduced.

## Failure, Concurrency, and Constraints

Existing typed schema errors carry unsupported versions, source binding failures,
invalid snapshots and external-proof rejection. Failure produces no state or page
projection. Existing page sizing and runtime read budgets remain authoritative.

## Verification and Change Impact

[PhysicalDatabaseSchemaTests](../../Tests/PhysicalDesignDatabaseIntegrationTests/PhysicalDatabaseSchemaTests.swift)
exercises public initialization, exact source preservation through codec and pages,
invalid source admission and all three external proof categories. Existing schema
round-trip and transitive PDK compatibility tests remain affected verification.
The RuntimeAdapter decodes these bytes before exact dependency validation and
materializes only authenticated bytes; no runtime mutation policy is changed.

Exact native top-level port geometry follows
[TopPorts](../../../../Products/PhysicalDesignEngine/Sources/PhysicalDesignCore/TopPorts/DESIGN.md).
Canonical ordering preserves the entire immutable port value, including local
rectangle, mapped layer, placement origin/orientation/status and use. These values
affect encoded payload and immutable facet identity. Source-bound missing geometry
is rejected by native snapshot admission before canonical state publication; old
point-only top pins cannot become a valid source-bound physical revision. Runtime
dependency admission follows the [RuntimeAdapter](../PhysicalDesignDatabaseRuntimeAdapter/DESIGN.md).

Exact retained route meaning follows
[RoutingGeometry](../../../../Products/PhysicalDesignEngine/Sources/PhysicalDesignCore/RoutingGeometry/DESIGN.md).
Canonical ordering preserves `Net.routingClass/defUse`, `Route.defStatus/defShape`
and each segment's signed ordered `endpointExtensions`. Construction, codec and
page projection retain absent qualification until an operation requires and
rejects it; canonicalization never supplies regular/ROUTED/half-width defaults.
Geometry and route-container changes contribute to immutable facet identity.

The current [RepairMeasurement contract](../../../../Products/PhysicalDesignEngine/Sources/PhysicalDesignCore/RepairMeasurement/DESIGN.md)
owns request/run-manifest schema 7 and native snapshot schema 2. This state stores
only the nested snapshot: its schema 2, optional net/repair ratios, ratio status and
`satisfiedRuleIDs` survive canonical ordering, codec and pages exactly. Unknown
ratios remain nil; legacy numeric records remain unverified. Request schema 7 is
external caller authority, not a ratio threshold or another persisted database
field. This adoption changes no persisted model, database schema v1 or native law.
