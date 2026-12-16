import SwiftData
import SwiftUI
import BuchhalterCore

/// The Shops pane: the online shops a book's page links to. Every change is
/// saved at once. The Mac edits the selected shop under the list; iOS opens a
/// page per shop.
struct ShopsSettingsPane: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var settings: [ListSettings]
    /// The Mac's selected row; on iOS the shop whose page is open.
    @State private var selection: UUID?
    @State private var isConfirmingRestore = false

    private var shops: [Shop] { ListSettings.shops(among: settings) }
    private var library: Library { Library(context: modelContext, undoManager: nil) }

    var body: some View {
        content
            .confirmationDialog("Restore the default shops?", isPresented: $isConfirmingRestore) {
                Button("Restore", role: .destructive) {
                    selection = nil
                    try? library.restoreDefaultShops()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your changes to the list are lost.")
            }
    }

    // MARK: Changes

    private func change(_ edit: (inout [Shop]) -> Void) {
        var list = library.shops()
        edit(&list)
        try? library.setShops(list)
    }

    /// Writes a shop's fields, unless it was removed meanwhile.
    private func update(_ shop: Shop) {
        change { list in
            guard let index = list.firstIndex(where: { $0.id == shop.id }) else { return }
            list[index] = shop
        }
    }

    private func add() {
        let shop = Shop()
        change { $0.append(shop) }
        selection = shop.id
    }

    private func remove(_ id: UUID) {
        change { $0.removeAll { $0.id == id } }
        if selection == id { selection = nil }
    }

    private func move(from source: IndexSet, to destination: Int) {
        change { $0.move(fromOffsets: source, toOffset: destination) }
    }

    private func name(of shop: Shop) -> Text {
        shop.trimmedName.isEmpty ? Text("New Shop") : Text(verbatim: shop.trimmedName)
    }

    #if os(macOS)
    // MARK: Mac

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("A book’s page shows these shops, in this order. Drag to reorder.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            // A fixed height: the window does not resize as shops come and go.
            List(selection: $selection) {
                ForEach(shops) { shop in
                    HStack(spacing: 10) {
                        name(of: shop)
                            .lineLimit(1)
                            .frame(width: 120, alignment: .leading)
                        Text(verbatim: shop.address)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .font(.system(size: 13))
                    .frame(height: 24)
                    .accessibilityAction(named: "Move Up") { shift(shop.id, by: -1) }
                    .accessibilityAction(named: "Move Down") { shift(shop.id, by: 1) }
                }
                .onMove(perform: move)
            }
            .listStyle(.plain)
            .frame(height: 180)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.3)) }
            .overlay {
                if shops.isEmpty { Text("No Shops").foregroundStyle(.secondary) }
            }
            .onDeleteCommand { if let selection { remove(selection) } }
            HStack(spacing: 6) {
                Button(action: add) { Image(systemName: "plus").frame(width: 14, height: 14) }
                    .accessibilityLabel("Add Shop")
                    .help("Add Shop")
                Button { if let selection { remove(selection) } } label: {
                    Image(systemName: "minus").frame(width: 14, height: 14)
                }
                .disabled(selected == nil)
                .accessibilityLabel("Remove Shop")
                .help("Remove Shop")
                Spacer()
                Button("Restore Default Shops") { isConfirmingRestore = true }
            }
            // One set of fields per shop, so typed text never moves to another row.
            ShopFields(shop: selected ?? Shop(), onChange: update)
                .id(selected?.id)
                .disabled(selected == nil)
        }
        .padding(.horizontal, 32)
        .padding(.top, 24)
        .padding(.bottom, 24)
        .frame(width: 620)
    }

    private var selected: Shop? { shops.first { $0.id == selection } }

    private func shift(_ id: UUID, by offset: Int) {
        guard let index = shops.firstIndex(where: { $0.id == id }), shops.indices.contains(index + offset) else { return }
        move(from: IndexSet(integer: index), to: offset > 0 ? index + 2 : index - 1)
    }
    #else
    // MARK: iPhone and iPad

    private static let rowHeight: CGFloat = 46

    private var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("A book’s page shows these shops, in this order. Drag to reorder, swipe to delete.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            List {
                ForEach(shops) { shop in
                    Button { selection = shop.id } label: {
                        HStack {
                            name(of: shop).foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(height: Self.rowHeight)
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                }
                .onMove(perform: move)
                .onDelete { offsets in
                    change { $0.remove(atOffsets: offsets) }
                }
            }
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, Self.rowHeight)
            .scrollDisabled(true)
            .frame(height: Self.rowHeight * CGFloat(max(shops.count, 1)))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.3)) }
            .overlay {
                if shops.isEmpty { Text("No Shops").foregroundStyle(.secondary) }
            }
            Button("Add Shop", action: add)
                .frame(minHeight: 36)
            Button("Restore Default Shops") { isConfirmingRestore = true }
                .frame(minHeight: 36)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .navigationDestination(item: $selection) { id in
            if let shop = shops.first(where: { $0.id == id }) {
                ScrollView {
                    ShopFields(shop: shop, onChange: update)
                        .padding(20)
                }
                .navigationTitle("Shop")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
    #endif
}

// MARK: Fields

/// Name and address of one shop. Each keystroke is saved, so closing the
/// window loses nothing; what is wrong with an address shows once the field
/// is left.
private struct ShopFields: View {
    var shop: Shop
    var onChange: (Shop) -> Void

    @State private var name: String
    @State private var address: String
    @FocusState private var focus: Field?

    private enum Field { case name, address }

    init(shop: Shop, onChange: @escaping (Shop) -> Void) {
        self.shop = shop
        self.onChange = onChange
        _name = State(initialValue: shop.name)
        _address = State(initialValue: shop.address)
    }

    /// Nothing while the address is being typed, or before there is one.
    private var problem: Shop.AddressProblem? {
        focus == .address || address.isEmpty ? nil : Shop(address: address).addressProblem
    }

    var body: some View {
        fields
            .autocorrectionDisabled()
            .textFieldStyle(.roundedBorder)
            .onChange(of: name) { save() }
            .onChange(of: address) { save() }
            // A change from another device shows, unless the field is being typed in.
            .onChange(of: shop.name) { if focus != .name { name = shop.name } }
            .onChange(of: shop.address) { if focus != .address { address = shop.address } }
    }

    private func save() {
        guard name != shop.name || address != shop.address else { return }
        onChange(Shop(id: shop.id, name: name, address: address))
    }

    private var nameField: some View {
        TextField("Name", text: $name)
            .focused($focus, equals: .name)
            .labelsHidden()
    }

    private var addressField: some View {
        TextField("Address", text: $address)
            .focused($focus, equals: .address)
            .labelsHidden()
            #if os(iOS)
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            #endif
            .overlay {
                if problem != nil { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.red) }
            }
    }

    /// Two lines are reserved, so nothing moves when the hint becomes an error.
    private var hint: some View {
        Group {
            switch problem {
            case nil: Text("{search} is replaced with the book’s ISBN, or without one with its title and first author.")
            case .missingPlaceholder: Text("The address needs {search}. Until then the shop is not shown on books.")
            case .missingScheme: Text("The address must start with https:// or http://.")
            case .notAnAddress: Text("This is not a web address.")
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(problem == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
        .lineLimit(3, reservesSpace: true)
    }

    #if os(macOS)
    private var fields: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
            GridRow {
                Text("Name").gridColumnAlignment(.trailing)
                nameField
            }
            GridRow {
                Text("Address")
                addressField
            }
            GridRow {
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                hint
            }
        }
        .font(.system(size: 13))
    }
    #else
    private var fields: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Name").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            nameField
            Text("Address").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 8)
            addressField
            hint
        }
    }
    #endif
}
