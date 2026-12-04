// LookPresetTests.swift
// Swift Testing. The six looks: Classic equals today's defaults, text stays at 4.5:1 or more in every
// look, theme and appearance, accents stay visible, and the stored name reads safely.

import Testing
@testable import MenubarWindowsCore

@Suite("Look presets")
struct LookPresetTests {
    @Test("there are six looks and Classic is the default")
    func lineup() {
        #expect(LookPreset.allCases.map(\.rawValue) == ["classic", "blackNotch", "rounded", "compact", "amber", "mono"])
        #expect(LookPreset.defaultPreset == .classic)
        #expect(Set(LookPreset.allCases.map(\.title)).count == 6)
        #expect(LookPreset.allCases.allSatisfy { !$0.tagline.isEmpty })
    }

    @Test("Classic is exactly the look the app had before presets")
    func classicIsToday() {
        let classic = LookPreset.classic.values
        #expect(classic.theme == .system)
        #expect(classic.style == .square)
        #expect(classic.indicator == .brighterFill)
        #expect(classic.accent == .system)
        #expect(classic.tabHeightPercent == 85)
        #expect(classic.equalTabWidth)
        #expect(classic.label == .appAndTitle)
    }

    @Test("stored names are stable and an unknown name reads as Classic")
    func storedNames() {
        #expect(LookPreset(rawValue: "blackNotch") == .blackNotch)
        #expect(LookPreset(rawValue: "nonsense") == nil)
        #expect((LookPreset(rawValue: "nonsense") ?? .defaultPreset) == .classic)
    }

    @Test("every look differs from every other")
    func distinct() {
        let all = LookPreset.allCases.map(\.values)
        for (index, values) in all.enumerated() {
            #expect(!all.enumerated().contains { $0.offset != index && $0.element == values })
        }
    }

    @Test("tab height stays inside the Settings slider range")
    func heightRange() {
        for preset in LookPreset.allCases {
            #expect((50...100).contains(preset.values.tabHeightPercent))
        }
    }

    @Test("text is at least 4.5:1 in every look, appearance and state, over the worst and the usual backdrop")
    func textContrast() {
        for preset in LookPreset.allCases {
            let look = preset.values
            for light in [true, false] {
                for active in [true, false] {
                    let colors = TabPalette.colors(
                        pureBlack: look.theme == .black, light: light, active: active,
                        activeFill: look.indicator.showsFill
                    )
                    for backdrop in [TabPalette.worstBackdrop(light: light), TabPalette.materialBackdrop(light: light)] {
                        let ratio = TabPalette.contrast(colors, backdrop: backdrop)
                        #expect(ratio >= 4.5, "\(preset.title) light=\(light) active=\(active) backdrop=\(backdrop): \(ratio)")
                    }
                }
            }
        }
    }

    @Test("a fixed accent stays visible on the active tab in both appearances")
    func accentContrast() {
        for preset in LookPreset.allCases {
            let look = preset.values
            guard case .custom(let dark, let light) = look.accent, look.indicator.showsUnderline else { continue }
            for isLight in [true, false] {
                let accent = (isLight ? light : nil) ?? dark
                let colors = TabPalette.colors(
                    pureBlack: look.theme == .black, light: isLight, active: true,
                    activeFill: look.indicator.showsFill
                )
                let background = colors.fill.over(TabPalette.materialBackdrop(light: isLight))
                let ratio = Contrast.ratio(red: accent[0], green: accent[1], blue: accent[2], overGray: background)
                #expect(ratio >= 2.5, "\(preset.title) light=\(isLight): \(ratio)")
            }
        }
    }

    @Test("a look with two accent variants gives a lighter one for dark mode")
    func accentVariants() {
        for preset in LookPreset.allCases {
            guard case .custom(let dark, let light?) = preset.values.accent else { continue }
            #expect(dark.count == 4 && light.count == 4)
            #expect(Contrast.luminance(red: dark[0], green: dark[1], blue: dark[2])
                > Contrast.luminance(red: light[0], green: light[1], blue: light[2]))
        }
    }

    @Test("hex colors convert to sRGB components")
    func hex() {
        #expect(LookAccent.rgba(hex: 0xFF8000) == [1, Double(0x80) / 255, 0, 1])
        #expect(LookAccent.rgba(hex: 0x000000) == [0, 0, 0, 1])
    }

    @Test("RGB contrast agrees with the gray function")
    func rgbContrast() {
        #expect(abs(Contrast.ratio(red: 1, green: 1, blue: 1, overGray: 0) - 21) < 0.001)
        #expect(abs(Contrast.ratio(red: 0.5, green: 0.5, blue: 0.5, overGray: 0.5) - 1) < 0.001)
        #expect(abs(Contrast.ratio(red: 0.2, green: 0.2, blue: 0.2, overGray: 0.9) - Contrast.ratio(0.2, 0.9)) < 0.0001)
    }
}
