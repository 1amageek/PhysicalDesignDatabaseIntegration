import CircuiteFoundation
import CircuiteFoundationFoundation
import Foundation
import LogicIR
import PDKCore
import PDKDesignDatabaseSchema
import PDKStandardViews
import StandardCellLibraryDesignDatabaseSchema
import PhysicalDesignCore

/// Typed source fixtures exercise public admission without qualifying external files or NativeDRC.
struct PhysicalRuntimeInputs: Sendable {
    let manifest: PDKManifest
    let assetArtifacts: [String: ArtifactReference]
    let pdk: PDKDatabaseProcessState
    let views: [StandardCellLibraryView]
    let designArtifact: ArtifactReference
    let rtl: RTLDesign
    let gate: GateDesign
    let snapshot: PhysicalDesignSnapshot

    init() throws {
        let formats: [(String, PDKAssetRole, ArtifactKind, ArtifactFormat)] = [
            ("lef", .lef, .technology, .lef), ("gds", .gdsii, .layout, .gdsii),
            ("spice", .spice, .model, .spice), ("liberty", .liberty, .model, .liberty),
        ]
        let manifest = PDKManifest(processID: "fixture-process", version: "1.0.0",
            assets: formats.map { id, role, kind, format in
                PDKAssetReference(assetID: id, role: role, path: "\(id).\(format.rawValue)",
                    kind: kind, format: format, cornerIDs: id == "spice" || id == "liberty" ? ["tt"] : [])
            },
            layers: [PDKLayerDefinition(layerID: "metal1", name: "M1", number: 10,
                purpose: .metal, isRoutingLayer: true)],
            devices: [PDKDeviceDefinition(deviceID: "nmos", modelName: "nmos_model",
                terminals: [PDKDeviceTerminal(name: "D", role: .output, order: 0)])],
            corners: [PDKCornerDefinition(cornerID: "tt", pvt: PDKPVTCondition(
                process: PDKProcessCorner(name: "tt", nominal: true), voltage: 1.8,
                temperatureCelsius: 25), assetIDs: ["spice", "liberty"])],
            crossViewMappings: [
                PDKCrossViewMapping(mappingID: "lef-map", view: .lef, assetID: "lef", deviceIDs: ["nmos"]),
                PDKCrossViewMapping(mappingID: "gds-map", view: .gdsii, assetID: "gds", layerIDs: ["metal1"]),
                PDKCrossViewMapping(mappingID: "spice-map", view: .spice, assetID: "spice", deviceIDs: ["nmos"], cornerIDs: ["tt"]),
                PDKCrossViewMapping(mappingID: "liberty-map", view: .liberty, assetID: "liberty", deviceIDs: ["nmos"], cornerIDs: ["tt"]),
            ])
        var artifacts: [String: ArtifactReference] = [:]
        for (index, item) in formats.enumerated() {
            artifacts[item.0] = try Self.artifact(String(format: "%02x", index + 16),
                kind: "pdk.\(item.2.rawValue)", format: item.3)
        }
        self.manifest = manifest
        assetArtifacts = artifacts
        pdk = try PDKDatabaseProcessState(manifest: manifest,
            manifestArtifact: Self.artifact("0f", kind: "pdk.technology", format: .json), assetArtifacts: artifacts)
        views = try formats.map { id, _, _, format in
            guard let standardFormat = PDKStandardViewFormat(rawValue: format.rawValue),
                  let artifact = artifacts[id] else { throw PhysicalRuntimeTestError.expectedRoot }
            return try StandardCellLibraryView(assetID: id, inspection: PDKStandardViewIR(
                format: standardFormat,
                source: ArtifactLocator(location: ArtifactLocation(workspaceRelativePath: "views/\(id).\(format.rawValue)"),
                    role: .input, kind: artifact.descriptor.kind, format: format),
                sourceArtifact: artifact, libraryName: "fixture-library",
                layerNames: id == "lef" ? ["M1"] : [], physicalLayerNumbers: id == "gds" ? [10] : [],
                cellNames: id == "lef" || id == "liberty" ? ["nmos"] : [],
                modelNames: id == "spice" ? ["nmos_model"] : [],
                cornerNames: id == "spice" || id == "liberty" ? ["tt"] : [],
                libertyCells: id == "liberty" ? [PDKLibertyCell(name: "nmos", pinNames: ["D"], area: 1)] : [],
                elementCount: 1))
        }
        designArtifact = try Self.artifact("5e", kind: "layout", format: .def)
        let ports = [RTLPort(id: "clk-port", name: "clk", direction: .input),
                     RTLPort(id: "out-port", name: "n1", direction: .output)]
        rtl = RTLDesign(topModuleName: "top", modules: [RTLModule(id: "rtl-top", name: "top", ports: ports)])
        gate = GateDesign(topModuleName: "top", modules: [GateModule(id: "gate-top", name: "top", ports: ports,
            portBindings: [GatePortBinding(portID: "clk-port", netID: "clk-net"),
                           GatePortBinding(portID: "out-port", netID: "out-net")],
            nets: [GateNet(id: "clk-net", name: "clk"), GateNet(id: "out-net", name: "n1")])])
        snapshot = PhysicalDesignSnapshot(topCell: "top",
            die: .init(x: 0, y: 0, width: 100, height: 100),
            core: .init(x: 10, y: 10, width: 80, height: 80),
            cells: [.init(id: "cell", master: "nmos", x: 20, y: 20, width: 10, height: 10)],
            nets: [.init(id: "signal", pinIDs: [], antennaRatio: nil, maximumAntennaRatio: nil),
                   .init(id: "legacy", pinIDs: [], antennaRatio: 12, maximumAntennaRatio: 30)],
            routes: [.init(id: "route", netID: "signal", segments: [
                .init(id: "wire", layer: 10, x1: 20, y1: 20, x2: 40, y2: 20)])],
            antennaRepairs: [
                .init(id: "unavailable", netID: "signal", strategy: "jumper",
                    previousRatio: nil, resultingRatio: nil, ratioStatus: .unavailableFromNativeRuleVerdict,
                    satisfiedRuleIDs: ["antenna-rule-b", "antenna-rule-a"]),
                .init(id: "legacy", netID: "legacy", strategy: "jumper", previousRatio: 12, resultingRatio: 8),
                .init(id: "unspecified", netID: "legacy", strategy: "jumper", previousRatio: 12, resultingRatio: 8,
                    ratioStatus: nil, satisfiedRuleIDs: nil),
            ])
    }

    static func artifact(_ byte: String, kind: String, format: ArtifactFormat) throws -> ArtifactReference {
        try ArtifactReference(digest: ContentDigest(algorithm: .sha256,
            hexadecimalValue: String(repeating: byte, count: 32)), byteCount: 100,
            descriptor: ArtifactDescriptor(role: .input, kind: ArtifactKind(rawValue: kind), format: format))
    }
}
