#if DEBUG
  import Canopy
  import SwiftUI

  /// How the catalog draws a state: the switches its toolbar holds, each also read from the
  /// launch arguments (`-catalogDark YES`, `-catalogRTL YES`, `-catalogBrand YES`,
  /// `-catalogCard YES`; `-catalogBare YES` hides the toolbar for a clean screen).
  struct CatalogLook: Equatable {
    var dark = false
    var rightToLeft = false
    var brand = false
    /// The bordered card, drawn at the theme's breakpoint and scaled to fit, rather than the
    /// compact card a phone draws.
    var card = false
    var bare = false

    /// The look the launch arguments ask for.
    static func launched(_ defaults: UserDefaults = .standard) -> CatalogLook {
      CatalogLook(
        dark: defaults.bool(forKey: "catalogDark"),
        rightToLeft: defaults.bool(forKey: "catalogRTL"),
        brand: defaults.bool(forKey: "catalogBrand"),
        card: defaults.bool(forKey: "catalogCard"),
        bare: defaults.bool(forKey: "catalogBare"))
    }
  }

  /// Every state the screen tests draw, listed by screen, the account form's after the sign-in
  /// form's, then the loading and failed-load states; tapping one shows it full screen, drawn by the real views, where typing works but
  /// nothing is sent. `-catalogState <group>/<state>` opens on that state.
  struct FormCatalogView: View {
    private let catalog: Result<FormCatalog, any Error>
    private let rightToLeft: FormCatalog?
    private let brandTheme: DirectAuthTheme?

    @State private var look = CatalogLook.launched()
    @State private var shown: CatalogPick?

    /// A catalog over the recorded configuration, wording and look (each as the API answers it),
    /// with, where given, a right-to-left wording and a branded look to switch to. Without a
    /// right-to-left wording, the switch draws the recorded words right to left.
    /// `accountText` is the account form's words, as `get_text` answers a read naming it.
    init(
      config: Data, text: Data, theme: Data, accountText: Data? = nil,
      rightToLeftText: Data? = nil, brandTheme: Data? = nil
    ) {
      catalog = Result {
        try FormCatalog(config: config, text: text, theme: theme, accountText: accountText)
      }
      rightToLeft = try? FormCatalog(
        config: config, text: rightToLeftText ?? FormCatalogView.rightToLeft(text), theme: theme,
        accountText: accountText)
      self.brandTheme = brandTheme.flatMap {
        try? JSONDecoder().decode(DirectAuthTheme.self, from: $0)
      }
      _shown = State(
        initialValue: UserDefaults.standard.string(forKey: "catalogState").map(CatalogPick.init))
    }

    /// `text` with its direction set to right to left.
    static func rightToLeft(_ text: Data) -> Data {
      guard var json = try? JSONSerialization.jsonObject(with: text) as? [String: Any] else {
        return text
      }

      json["direction"] = "rtl"

      return (try? JSONSerialization.data(withJSONObject: json)) ?? text
    }

    var body: some View {
      switch catalog {
      case .failure(let error):
        Text(String(describing: error))
          .padding()
      case .success(let catalog):
        NavigationView {
          List {
            ForEach(catalog.groups) { group in
              Section(group.id) {
                ForEach(group.entries) { entry in
                  pick(entry.id, entry.name)
                }
              }
            }

            ForEach(catalog.accountGroups) { group in
              Section(group.id) {
                ForEach(group.entries) { entry in
                  pick(entry.id, entry.name)
                }
              }
            }

            Section(FormCatalogView.loadGroup) {
              ForEach(catalog.loads) { load in
                pick(load.id, String(load.id.dropFirst(FormCatalogView.loadGroup.count + 1)))
              }
            }
          }
          .navigationTitle(Text(verbatim: "Form states"))
        }
        .modifier(
          CatalogPresenter(shown: $shown) { pick in
            shownState(pick.id, catalog)
          })
      }
    }

    /// The group the loading and failed-load states are listed under.
    static let loadGroup = "load"

    private func closeState() {
      shown = nil
    }

    private func pick(_ id: String, _ name: String) -> some View {
      Button(name) {
        shown = CatalogPick(id: id)
      }
    }

    @ViewBuilder private func shownState(_ id: String, _ catalog: FormCatalog) -> some View {
      let theme = look.brand ? (brandTheme ?? catalog.theme) : catalog.theme
      let words = look.rightToLeft ? (rightToLeft ?? catalog) : catalog

      if let entry = words.entry(id) ?? catalog.entry(id) {
        CatalogFrame(
          id: id, text: entry.flow.words.text, theme: theme, look: $look,
          hasBrand: brandTheme != nil, close: closeState
        ) {
          CatalogScreen(entry: entry, theme: theme, look: look)
        }
      } else if let entry = words.accountEntry(id) ?? catalog.accountEntry(id) {
        CatalogFrame(
          id: id, text: entry.words.text, theme: theme, look: $look, hasBrand: brandTheme != nil,
          close: closeState
        ) {
          CatalogAccountScreen(entry: entry, theme: theme, look: look)
        }
      } else if let load = (words.loads + catalog.loads).first(where: { $0.id == id }) {
        CatalogFrame(
          id: id, text: words.text, theme: theme, look: $look, hasBrand: brandTheme != nil,
          close: closeState
        ) {
          FormStatusView(
            status: load.status, theme: load.themed ? theme : nil,
            appearance: CanopyFormAppearance(colorScheme: look.dark ? .dark : .light),
            perform: { _ in })
        }
      } else {
        CatalogFrame(
          id: id, text: words.text, theme: theme, look: $look, hasBrand: brandTheme != nil,
          close: closeState
        ) {
          Text(verbatim: "No state is named \(id).")
        }
      }
    }
  }

  /// The state the catalog shows, by its id.
  struct CatalogPick: Identifiable {
    let id: String
  }

  /// Shows a state over the list: full screen on a phone.
  private struct CatalogPresenter<State: View>: ViewModifier {
    @Binding var shown: CatalogPick?
    let state: (CatalogPick) -> State

    func body(content: Content) -> some View {
      #if os(iOS)
        content.fullScreenCover(item: $shown) { pick in
          state(pick)
        }
      #else
        content.sheet(item: $shown) { pick in
          state(pick)
        }
      #endif
    }
  }

  /// One screen of the form, where typing works but nothing is sent.
  struct CatalogScreen: View {
    let entry: FormCatalog.Entry
    let theme: DirectAuthTheme
    let look: CatalogLook

    @State private var fields: FormFields

    init(entry: FormCatalog.Entry, theme: DirectAuthTheme, look: CatalogLook) {
      self.entry = entry
      self.theme = theme
      self.look = look
      _fields = State(initialValue: entry.fields)
    }

    var body: some View {
      ScreenView(
        content: entry.content(fields), theme: theme,
        appearance: CanopyFormAppearance(colorScheme: look.dark ? .dark : .light),
        fields: $fields, perform: { _ in })
    }
  }

  /// One screen of the account form, where typing works but nothing is sent.
  struct CatalogAccountScreen: View {
    let entry: FormCatalog.AccountEntry
    let theme: DirectAuthTheme
    let look: CatalogLook

    @State private var fields: FormFields

    init(entry: FormCatalog.AccountEntry, theme: DirectAuthTheme, look: CatalogLook) {
      self.entry = entry
      self.theme = theme
      self.look = look
      _fields = State(initialValue: entry.fields)
    }

    var body: some View {
      ScreenView(
        content: entry.content(fields), theme: theme,
        appearance: CanopyFormAppearance(colorScheme: look.dark ? .dark : .light),
        fields: $fields, perform: { _ in })
    }
  }

  /// A state full screen, in the words' language and at the width the look asks for, with the
  /// toolbar that switches how it is drawn.
  struct CatalogFrame<Form: View>: View {
    let id: String
    let text: DirectAuthText
    let theme: DirectAuthTheme
    @Binding var look: CatalogLook
    let hasBrand: Bool
    let close: () -> Void
    @ViewBuilder let form: () -> Form

    var body: some View {
      VStack(spacing: .zero) {
        CatalogWidth(card: look.card, breakpoint: CGFloat(theme.metrics.compact.breakpoint)) {
          form()
        }
        .modifier(FormLanguage(text: text))

        if !look.bare {
          toolbar
        }
      }
    }

    private var toolbar: some View {
      VStack(alignment: .leading) {
        Text(verbatim: id)
          .font(.caption.monospaced())
          .lineLimit(1)
          .truncationMode(.middle)

        HStack {
          Toggle(isOn: $look.dark) { Text(verbatim: "Dark") }
          Toggle(isOn: $look.rightToLeft) { Text(verbatim: "RTL") }
        }

        HStack {
          Toggle(isOn: $look.brand) { Text(verbatim: "Brand") }
            .disabled(!hasBrand)
          Toggle(isOn: $look.card) { Text(verbatim: "Card") }
        }

        HStack {
          Button {
            look.bare = true
          } label: {
            Text(verbatim: "Hide toolbar")
          }

          Spacer()

          Button(action: close) {
            Text(verbatim: "Close")
          }
        }
      }
      .font(.footnote)
      .padding()
      .background(.bar)
    }
  }

  /// The form at the width the catalog asks for: under the theme's breakpoint for the compact
  /// card, or at least the breakpoint for the bordered card, scaled down to fit a narrower screen.
  private struct CatalogWidth<Form: View>: View {
    let card: Bool
    let breakpoint: CGFloat
    @ViewBuilder let form: () -> Form

    var body: some View {
      GeometryReader { proxy in
        let given = proxy.size.width
        let width = card ? max(given, breakpoint) : min(given, breakpoint.nextDown)
        let scale = min(ResolvedTheme.unscaled, given / width)

        form()
          .frame(width: width, height: proxy.size.height / scale)
          .scaleEffect(scale, anchor: .topLeading)
          .frame(width: given, height: proxy.size.height, alignment: .topLeading)
      }
    }
  }
#endif
