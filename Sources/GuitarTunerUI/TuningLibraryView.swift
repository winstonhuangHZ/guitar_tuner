import GuitarTunerKit
import SwiftUI

struct TuningLibraryView: View {
    @Environment(\.dismiss) private var dismiss
    let controller: TunerController
    @FocusState private var searchFocused: Bool
    @State private var category = "All"
    @State private var query = ""
    @State private var selected: TuningPreset?
    @State private var editing: TuningPreset?
    @State private var editorPresented = false
    @State private var confirmsDelete = false
    @State private var expandedGroups: Set<String> = []

    private let categories = ["All", "Favorites", "Recent", "Instrument", "Artist", "Musical structure", "Genre / use case", "Custom"]
    private var quick: QuickSelections { .shared }

    private struct Group: Identifiable {
        let name: String
        let presets: [TuningPreset]
        var id: String { name }
    }

    private var all: [TuningPreset] { TuningPreset.all + controller.customPresets }

    private func list(_ ids: [String]) -> [TuningPreset] {
        ids.compactMap { id in all.first { $0.id == id } }
    }

    private func group(_ name: String, _ presets: [TuningPreset]) -> Group {
        Group(name: name, presets: presets)
    }

    private var guitarGroups: [Group] {
        [
            group("Standard", [.standardGuitar, .halfStepDown, .dStandard, .cStandard]),
            group("Drop", [.dropD, .doubleDropD, .dropCSharp, .dropC, .dropB, .dropA]),
            group("Open", [.openD, .openE, .openG, .openGFiveString, .openA, .openC, .openDMinor, .openGMinor]),
            group("Modal / Experimental", [.dadgad, .modalG, .daddad, .allFourths, .ostrich, .nashville, .nickDrake, .newStandard]),
            group("Extended range / Baritone", [.sevenStringStandard, .sevenStringDropA, .eightStringStandard, .baritoneB])
        ]
    }

    private func groups(for category: String) -> [Group] {
        let builtIn = TuningPreset.all
        switch category {
        case "Favorites": return [group("Favorites", list(quick.favoriteTunings))]
        case "Recent": return [group("Recent", list(quick.recentTunings))]
        case "Custom": return [group("Custom", controller.customPresets)]
        case "Instrument":
            return [
                group("Guitar", guitarGroups.flatMap(\.presets)),
                group("Bass", builtIn.filter { $0.instrument == "Bass" }),
                group("Ukulele", builtIn.filter { $0.instrument == "Ukulele" }),
                group("Mandolin / Banjo / Lap Steel / Tenor Guitar", builtIn.filter { $0.instrument == "Other" }),
                group("General", [.chromatic])
            ]
        case "Artist":
            return [
                group("Associated with Jimmy Page", [.standardGuitar, .dadgad, .openA, .openG, .dropD]),
                group("Associated with Keith Richards", [TuningPreset.openGFiveString, .openD]),
                group("Associated with Joni Mitchell", [.openD, .openG, .dropD]),
                group("Associated with Nick Drake", [.nickDrake]),
                group("Associated with Lou Reed", [.ostrich]),
                group("Associated with Robert Fripp", [.newStandard]),
                group("Associated with Stephen Stills", [.daddad, .dropD])
            ]
        case "Musical structure":
            return [
                group("Standard / Chromatic", [.chromatic, .standardGuitar, .halfStepDown, .dStandard, .cStandard]),
                group("Drop tunings", [.dropD, .doubleDropD, .dropCSharp, .dropC, .dropB, .dropA, .bassDropD]),
                group("Open major", [.openD, .openE, .openG, TuningPreset.openGFiveString, .openA, .openC]),
                group("Open minor", [.openDMinor, .openGMinor]),
                group("Modal", [.dadgad, .modalG, .daddad]),
                group("Symmetrical / Repeating", [.allFourths, .ostrich]),
                group("High-strung", [.nashville]),
                group("Extended range", [.sevenStringStandard, .sevenStringDropA, .eightStringStandard, .baritoneB])
            ]
        case "Genre / use case":
            return [
                group("Blues / Slide", [.openG, .openD, .openE]),
                group("Folk / Fingerstyle", [.dadgad, .daddad, .openC, .modalG]),
                group("Heavy / Metal", [.dropC, .dropB, .dropA, .sevenStringStandard, .sevenStringDropA, .eightStringStandard]),
                group("Experimental / Drone", [.ostrich, .allFourths, .newStandard] + controller.customPresets),
                group("Beginner-friendly", [.standardGuitar, .dropD, .openG])
            ]
        default: return [group("All tunings", all)]
        }
    }

    private var filteredGroups: [Group] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return groups(for: category).filter { !$0.presets.isEmpty } }

        let indexGroups = ["Instrument", "Artist", "Musical structure", "Genre / use case"]
            .flatMap { groups(for: $0) } + guitarGroups
        let matches = all.filter { preset in
            let labels = indexGroups.filter { group in
                group.presets.contains { $0.id == preset.id }
            }.map(\.name)
            return TuningSearch.matches(preset, query: text, labels: labels + labels.map(ToolkitStrings.text) + [ToolkitStrings.text(preset.instrument)])
        }
        return matches.isEmpty ? [] : [group("Search results", matches)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    libraryTitle
                    Spacer(minLength: 16)
                    headerActions
                }
                VStack(alignment: .leading, spacing: 12) {
                    libraryTitle
                    HStack {
                        Spacer()
                        headerActions
                    }
                }
            }
            #if os(macOS)
            HStack(alignment: .top, spacing: 16) {
                navigation.frame(width: 180)
                content
            }
            #else
            ScrollView(.horizontal) {
                HStack(spacing: 5) { categoryButtons }
            }
            .scrollIndicators(.hidden)
            .accessibilityLabel(ToolkitStrings.text("Tuning categories"))
            content
            #endif
        }
        .padding(20)
        .background(TunerTheme.background)
        #if os(macOS)
        .frame(minWidth: 660, minHeight: 510)
        #endif
        .sheet(isPresented: $editorPresented, onDismiss: {
            if let selected {
                self.selected = all.first { $0.id == selected.id }
            }
        }) {
            CustomTuningEditor(controller: controller, preset: editing)
        }
        .confirmationDialog(ToolkitStrings.text("Delete this custom tuning?"), isPresented: $confirmsDelete) {
            Button(ToolkitStrings.text("Delete"), role: .destructive) {
                if let selected { controller.deleteCustomPreset(id: selected.id) }
                selected = nil
            }
        }
    }

    private var libraryTitle: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(ToolkitStrings.text("Tuning Library")).toolkitPageTitle()
            Text(ToolkitStrings.format("Current · %@", controller.preset.name)).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var headerActions: some View {
        HStack(spacing: 8) {
            Button(ToolkitStrings.text("New tuning"), systemImage: "plus") {
                editing = nil
                editorPresented = true
            }
            Button(ToolkitStrings.text("Done")) { dismiss() }
        }
        .buttonStyle(ToolkitButtonStyle())
        .fixedSize()
    }

    private var navigation: some View {
        VStack(alignment: .leading, spacing: 4) {
            categoryButtons
        }
    }

    private var categoryButtons: some View {
        ForEach(categories, id: \.self) { item in
            Button { category = item } label: {
                Text(ToolkitStrings.text(item)).frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(ToolkitButtonStyle(prominent: category == item))
            .accessibilityAddTraits(category == item ? .isSelected : [])
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(ToolkitStrings.text("Search tunings, notes, artists or styles"), text: $query)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                if !query.isEmpty {
                    Button {
                        query = ""
                        searchFocused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(ToolkitButtonStyle())
                    .accessibilityLabel(ToolkitStrings.text("Clear search"))
                }
            }
            .padding(10)
            .tunerInset(cornerRadius: TunerTheme.controlRadius)
            .overlay {
                RoundedRectangle(cornerRadius: TunerTheme.controlRadius)
                    .strokeBorder(searchFocused ? TunerTheme.accent : TunerTheme.hairline)
                    .allowsHitTesting(false)
            }

            Text(ToolkitStrings.text(category)).tunerSectionTitle()


            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if filteredGroups.isEmpty {
                        Text(category == "Favorites" && query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                             ? ToolkitStrings.text("No favorite tunings yet") : ToolkitStrings.text("No tunings found"))
                            .foregroundStyle(.secondary).padding()
                    }
                    ForEach(filteredGroups) { group in
                        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                            category != "All" && category != "Favorites" {
                            categoryGroup(group)
                        } else {
                            VStack(alignment: .leading, spacing: 8) {
                                if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    Text(ToolkitStrings.text(group.name)).tunerSectionTitle()
                                }
                                ForEach(group.presets) { preset in
                                    row(preset, tag: tag(for: preset, group: group.name))
                                }
                            }
                        }
                    }
                }
            }
            if let selected { detail(selected) }
        }
    }

    private func categoryGroup(_ group: Group) -> some View {
        let key = category + "|" + group.name
        return DisclosureGroup(isExpanded: Binding(
            get: { expandedGroups.contains(key) },
            set: { expanded in
                if expanded { expandedGroups.insert(key) }
                else { expandedGroups.remove(key) }
            }
        )) {
            VStack(spacing: 8) {
                if category == "Instrument" && group.name == "Guitar" {
                    ForEach(guitarGroups) { subgroup in
                        nestedGuitarGroup(subgroup)
                    }
                } else {
                    ForEach(group.presets) { preset in
                        row(preset, tag: tag(for: preset, group: group.name))
                    }
                }
            }.padding(.top, 10)
        } label: {
            HStack {
                Text(ToolkitStrings.text(group.name)).font(.system(.body, design: .rounded).weight(.bold))
                Spacer()
                Text("\(group.presets.count)").font(.caption).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .tint(TunerTheme.accent)
        .padding(14)
        .background(TunerTheme.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(TunerTheme.hairline))
    }

    private func nestedGuitarGroup(_ group: Group) -> some View {
        let key = "Instrument|Guitar|" + group.name
        return DisclosureGroup(isExpanded: Binding(
            get: { expandedGroups.contains(key) },
            set: { expanded in
                if expanded { expandedGroups.insert(key) }
                else { expandedGroups.remove(key) }
            }
        )) {
            VStack(spacing: 8) {
                ForEach(group.presets) { preset in row(preset, tag: group.name) }
            }.padding(.top, 10)
        } label: {
            HStack {
                Text(ToolkitStrings.text(group.name)).font(.body.weight(.semibold))
                Spacer()
                Text("\(group.presets.count)").font(.caption).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .tint(TunerTheme.accent)
        .padding(12)
        .background(TunerTheme.subtleFill, in: RoundedRectangle(cornerRadius: 12))
    }

    private func tag(for preset: TuningPreset, group: String) -> String {
        guard group == "All tunings" || group == "Favorites" || group == "Recent" || group == "Search results" else { return group }
        if controller.customPresets.contains(where: { $0.id == preset.id }) { return "Custom" }
        if preset.isChromatic { return "Chromatic" }
        if preset.id.contains("drop") { return "Drop" }
        if preset.id.contains("open") { return "Open" }
        if preset.id.contains("modal") || preset.id.contains("dadgad") || preset.id.contains("daddad") { return "Modal" }
        if preset.instrument == "Extended range" { return "Extended range" }
        return "Standard / Alternate"
    }

    private func row(_ preset: TuningPreset, tag: String) -> some View {
        Button { selected = preset } label: {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: selected?.id == preset.id ? "checkmark.circle.fill" : "tuningfork")
                    .frame(width: 22).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(preset.name).font(.body.weight(.semibold))
                        if controller.preset.id == preset.id { Text(ToolkitStrings.text("Current")).font(.caption).foregroundStyle(.secondary) }
                    }
                    Text(preset.isChromatic ? ToolkitStrings.text("Chromatic") : preset.strings.map(\.noteName).joined(separator: " · "))
                        .font(.caption.monospaced()).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(ToolkitStrings.text(preset.instrument)).font(.caption.weight(.medium))
                    Text(ToolkitStrings.text(tag)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                if quick.favoriteTunings.contains(preset.id) { Image(systemName: "star.fill").font(.caption) }
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(ToolkitButtonStyle())
        .accessibilityAddTraits(selected?.id == preset.id ? .isSelected : [])
    }

    private func detail(_ preset: TuningPreset) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(preset.name).font(.system(.headline, design: .rounded))
                    Text(ToolkitStrings.text(preset.instrument)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    quick.toggleFavorite(tuning: preset)
                } label: {
                    Label(quick.favoriteTunings.contains(preset.id) ? ToolkitStrings.text("Remove favorite") : ToolkitStrings.text("Favorite"),
                          systemImage: quick.favoriteTunings.contains(preset.id) ? "star.fill" : "star")
                }.buttonStyle(ToolkitButtonStyle())
            }
            Text(preset.isChromatic ? ToolkitStrings.text("Tracks the nearest semitone") : preset.strings.map(\.detailedName).joined(separator: "  ·  "))
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button(ToolkitStrings.text("Use tuning")) {
                    controller.preset = preset
                    dismiss()
                }.buttonStyle(ToolkitButtonStyle(prominent: true))
                if controller.customPresets.contains(where: { $0.id == preset.id }) {
                    Button(ToolkitStrings.text("Edit")) { editing = preset; editorPresented = true }.buttonStyle(ToolkitButtonStyle())
                    Button(ToolkitStrings.text("Delete"), role: .destructive) { confirmsDelete = true }.buttonStyle(ToolkitButtonStyle())
                }
            }
        }.tunerCard()
    }
}
