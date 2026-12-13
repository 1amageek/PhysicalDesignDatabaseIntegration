# PhysicalDesignDatabaseIntegration

## Purpose and Scope

This host-only package binds canonical physical design values to DesignDatabase.
Parent: [LSI](../../DESIGN.md). The changed schema contract is owned by
[PhysicalDesignDatabaseSchema](Sources/PhysicalDesignDatabaseSchema/DESIGN.md).
The [RuntimeAdapter](Sources/PhysicalDesignDatabaseRuntimeAdapter/DESIGN.md)
composes that schema with the database runtime.

## Responsibilities and Boundaries

The schema owns deterministic nonexecution state, source identities, canonical
encoding and immutable facet pages. RuntimeAdapter validates exact dependencies
and materializes authenticated canonical bytes through database public APIs.
Execution, artifact availability, geometry source loading and verification verdicts
remain outside canonical state.

## Related Designs

| Design | Relationship | Contract Used | Cautions |
|---|---|---|---|
| [Schema](Sources/PhysicalDesignDatabaseSchema/DESIGN.md) | child | Canonical state and payload | Source reference values are retained |
| [RuntimeAdapter](Sources/PhysicalDesignDatabaseRuntimeAdapter/DESIGN.md) | child | Exact dependency admission | Fixed public database APIs |
| [DesignDatabase](../../Foundation/DesignDatabase/DESIGN.md) | depends on | Exact revisions and mutation adapters | No private database API |
| [PhysicalDesignCore](../../Products/PhysicalDesignEngine/Sources/PhysicalDesignCore/DESIGN.md) | depends on | Snapshot values and validation | Exact pinned API; no execution claim |

## Architecture

```text
PhysicalDesignSnapshot -> PhysicalDatabaseState -> canonical codec -> facet pages
                                                           -> immutable plan
RuntimeAdapter -> exact dependency admission -> authenticated page materialization
```

## Contracts and Invariants

The package consumes the schema's validated canonical bytes without changing their
meaning. Source artifact references contribute to content identity; availability
and runtime execution evidence do not. Validation failure publishes no canonical
state. See the schema owner for the lossless ordering contract.

## Verification and Change Impact

The package manifest consumes the [CoreSpice host deployment contract](../../Products/CoreSpice/DESIGN.md#responsibilities-and-boundaries) through its exact dependency closure. Changes to that contract require resolution and affected host-product verification.

Public schema tests verify state construction, encoding and page projection.
Runtime read/materialization uses the same canonical codec. A changed canonical
field requires rechecking that payload identity and runtime validation remain exact;
this correction does not change database storage APIs or execution policy.

Top-level native port meaning is owned by
[PhysicalDesignCore TopPorts](../../Products/PhysicalDesignEngine/Sources/PhysicalDesignCore/TopPorts/DESIGN.md);
the schema and runtime preserve those exact values and reject invalid payloads.

## Exact PDK Identity Dependency Adoption

[Package.swift](Package.swift) owns the exact revisions consumed by this package.
This adoption consumes the updated PDKCore product directly or transitively.
[Checked PDK identity values](../../Foundation/PDKKit/Sources/PDKCore/Identity/DESIGN.md)
and their immutable schema-2 representation remain owned by the lower contract.
Manifest discovery/exact loading remains owned by
[PDKDiscovery](../../Foundation/PDKKit/Sources/PDKDiscovery/ManifestLoading/DESIGN.md).
Transitive revisions must agree with the composing Xcircuite graph without overrides.
This dependency change preserves this package's domain implementation; lower
behavioral evidence and host identity/provenance tests establish the consumed
contract, not process qualification or unexecuted domain test coverage.

## Actual-Cell Host Contract Adoption

The exact dependency closure consumes validated host serialization and checked actual-cell Runtime contracts. Legacy domain state remains under its existing owner; no stored structure or execution status becomes functional proof. The package manifest owns revision identity. Resolution and composing host integration verify dependency adoption; semantic evidence remains owned by the changed lower components.

## Final Dependency Floor Compatibility

[Package.swift](Package.swift) owns the final exact lower dependency selectors.
The Native DEF grammar correction is outside this package's JSON codec/state
validation path; the Native snapshot model source remains unchanged. The existing
public SQLite `exactDependenciesPublicationAndBoundedReadLifecycle` method composes
four lower contributions and verifies exact roots/layers/masters, inherited PDK
content compatibility, invalidation, bounded live reads, current claims and retained
exact reopening. It preserves snapshot schema 2, unknown and legacy ratios,
optional status and exact rule IDs; request schema 7 remains external caller
authority. Existing schema/reader evidence remains valid. This adoption changes no
model, codec, parser, measurement law or qualification authority; NativeDRC and
manufacturing qualification remain outside this database evidence.

The exact Physical adoption consumes DRCEngine's preserved external execution
failure and pending cleanup ownership through the
[Physical Native compatibility contract](../../Products/PhysicalDesignEngine/DESIGN.md).
This package's JSON codec, schema and runtime source remain unchanged; the existing
public SQLite consumer method verifies exact publication and bounded reads against
the adopted graph. External process ownership and Native measurement evidence
remain owned by their lower components.

The retired LogicEngine surface cleanup is adopted through exact Physical and
Logic database revisions that agree on the current Core/Runtime dependency.
The same public SQLite method verifies four contributed domains, schema-2
projection, optional metrics/status/rule IDs and bounded payload ownership.
Checked actual-cell functional proof remains owned by the lower Logic loader;
this unchanged physical projection and codec do not introduce proof authority.
