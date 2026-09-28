import SwiftUI

/// Settings > About > Acknowledgements: what Saybol is built with and under which licence. The full
/// licence texts ship in Licenses.txt (MIT, BSD-2, Apache-2.0 and OFL require including them).
struct AcknowledgementsView: View {
    private struct Credit: Identifiable {
        let name: String
        let detail: String
        var id: String { name }
    }

    private let software = [
        Credit(name: "TalkingHead", detail: "3D character animation. MIT, Copyright (c) 2024 Mika Suominen."),
        Credit(name: "three.js", detail: "3D graphics. MIT, Copyright 2010-2025 Three.js Authors."),
        Credit(name: "meshoptimizer and fflate", detail: "Unpack the 3D models. MIT, Copyright 2016-2024 Arseny Kapoulkine; 101arrowz."),
        Credit(name: "llama.cpp", detail: "Runs the Basic and Smarter brains. MIT, Copyright (c) 2023-2026 The ggml authors."),
        Credit(name: "FluidAudio", detail: "Voice, voice detection and speech tools. Apache 2.0, FluidInference. Includes NVIDIA NeMo Text Processing (Apache 2.0, Copyright NVIDIA Corporation & Affiliates) and the components listed in the full licence texts."),
    ]
    private let models = [
        Credit(name: "Kokoro-82M", detail: "The characters' voices. Apache 2.0, hexgrad; Core ML version by FluidInference."),
        Credit(name: "Qwen3 4B and 1.7B", detail: "The Smarter and Basic brains. Apache 2.0, Qwen team, Alibaba Cloud; GGUF files by Unsloth."),
        Credit(name: "Smart Turn v3.2", detail: "Knows when you've finished speaking. BSD 2-Clause, Copyright (c) 2024-2025 Daily; Core ML version by aufklarer."),
        Credit(name: "Silero VAD", detail: "Hears when you start speaking. MIT, Silero Team; Core ML version by FluidInference."),
        Credit(name: "Apple", detail: "Speech recognition and the Standard brain (Apple Intelligence), on your iPhone."),
    ]
    private let assets = [
        Credit(name: "Room photos", detail: "Poly Haven, CC0 (public domain)."),
        Credit(name: "Saybol wordmark", detail: "Drawn with the Leckerli One font, SIL Open Font License, Copyright (c) 2011 Gesine Todt."),
        Credit(name: "Character models", detail: "Beta placeholders, to be replaced before a public release. Maya's model was made with Ready Player Me, from the TalkingHead project, licensed CC BY-NC 4.0 (non-commercial); our images of her are modified renders. Emma's model was made with VRoid Studio, from the TalkingHead project, for non-commercial use."),
        Credit(name: "Trademarks", detail: "iPhone, Apple Intelligence and TestFlight are trademarks of Apple Inc. Saybol is not affiliated with or endorsed by Apple."),
    ]

    var body: some View {
        List {
            section("Software", software)
            section("AI models", models)
            section("Pictures and fonts", assets)
            Section {
                NavigationLink("Full licence texts") { LicenceText() }
            }
        }
        .navigationTitle("Acknowledgements")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(_ title: String, _ credits: [Credit]) -> some View {
        Section(title) {
            ForEach(credits) { c in
                VStack(alignment: .leading, spacing: 3) {
                    Text(c.name).font(.subheadline.weight(.semibold))
                    Text(c.detail).font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }
        }
    }
}

private struct LicenceText: View {
    private let text = Bundle.main.url(forResource: "Licenses", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "Licence texts not found."

    var body: some View {
        ScrollView {
            Text(text).font(.caption.monospaced()).textSelection(.enabled).padding()
        }
        .navigationTitle("Licences")
        .navigationBarTitleDisplayMode(.inline)
    }
}
