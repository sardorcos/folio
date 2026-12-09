import SwiftUI

struct FolioHomeView: View {
    @ObservedObject var store: FolioStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("folio.homeGuideDismissed") private var guideDismissed = false

    private var columns: [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize ? 1 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 10), count: count)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 23) {
                brandHeader
                introduction
                mainActions
                if !store.draft.isEmpty { draftCard }
                if !guideDismissed && store.draft.isEmpty && store.recentDocuments.isEmpty { guide }
                tools
                recentFiles
                privacyLine
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 30)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(FolioTheme.canvas)
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityIdentifier("folio.home")
    }

    private var brandHeader: some View {
        HStack(spacing: 11) {
            FolioBrandMark(size: 40)
            Text(verbatim: "FOLIO")
                .font(.title3.weight(.heavy))
                .tracking(0.7)
            Spacer()
            Button {
                store.tab = .settings
            } label: {
                Image(systemName: "gearshape")
                    .font(.title3)
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(FolioTheme.card, in: Circle())
            }
            .accessibilityLabel("Настройки приложения")
        }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("Соберите PDF из файлов, фото и сканов")
                .font(.system(.title, design: .rounded, weight: .bold))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Меняйте порядок страниц, уменьшайте размер и сохраняйте готовый документ.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(3)
        }
    }

    private var mainActions: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            addButton
            scanButton
        }
    }

    private var addButton: some View {
        Button {
            store.startTask(.documents)
        } label: {
            Label("Добавить файлы", systemImage: "plus")
        }
        .buttonStyle(FolioPrimaryButtonStyle())
        .accessibilityIdentifier("folio.addFiles")
    }

    private var scanButton: some View {
        Button {
            store.startTask(.scan)
        } label: {
            Label("Сканировать", systemImage: "viewfinder")
        }
        .buttonStyle(FolioSecondaryButtonStyle())
        .accessibilityIdentifier("folio.scan")
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 10) {
            FolioSectionHeader(title: "Что нужно сделать?")
            LazyVGrid(columns: columns, spacing: 10) {
                FolioToolTile(name: "Объединить PDF", detail: "Несколько файлов в один", symbol: "doc.on.doc") {
                    store.startTask(.documents)
                }
                FolioToolTile(name: "Фото в PDF", detail: "Снимки из галереи", symbol: "photo.on.rectangle") {
                    store.startTask(.photographs)
                }
                FolioToolTile(name: "Изменить страницы", detail: "Порядок и поворот", symbol: "rectangle.3.group") {
                    store.editPages()
                }
                FolioToolTile(name: "Уменьшить размер", detail: "Фото, сканы и PDF", symbol: "arrow.down.right.and.arrow.up.left") {
                    store.startTask(.compression)
                }
            }
        }
    }

    private var draftCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            FolioSectionHeader(title: "Продолжить работу")
            Button { store.continueDraft() } label: {
                HStack(spacing: 12) {
                    Image(systemName: "doc.text.image")
                        .font(.title)
                        .foregroundStyle(FolioTheme.blue)
                        .frame(width: 52, height: 66)
                        .background(FolioTheme.blueSoft, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Незавершённый PDF")
                            .font(.headline).foregroundStyle(.primary)
                        Text(verbatim: "\(FolioPlural.documents(store.draftSourceCount)) · \(FolioPlural.pages(store.draft.count))")
                            .font(.footnote).foregroundStyle(.secondary)
                        Text("Продолжить сборку")
                            .font(.footnote.weight(.semibold)).foregroundStyle(FolioTheme.blue)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .padding(14)
                .background(FolioTheme.card, in: RoundedRectangle(cornerRadius: FolioTheme.corner))
            }
            .buttonStyle(FolioQuietButtonStyle())
            .accessibilityElement(children: .combine)
        }
    }

    private var recentFiles: some View {
        VStack(alignment: .leading, spacing: 10) {
            FolioSectionHeader(title: "Недавние", trailing: "Все файлы") { store.tab = .files }
            if store.recentDocuments.isEmpty {
                Text("Здесь появятся ваши готовые документы")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(19)
                    .frame(maxWidth: .infinity)
                    .background(FolioTheme.card, in: RoundedRectangle(cornerRadius: FolioTheme.corner))
            } else {
                VStack(spacing: 0) {
                    ForEach(store.recentDocuments) { document in
                        NavigationLink(value: FolioRoute.document(document.id)) {
                            FolioFileRow(document: document)
                        }
                        .buttonStyle(.plain)
                        if document.id != store.recentDocuments.last?.id { Divider().padding(.leading, 60) }
                    }
                }
                .padding(.horizontal, 14)
                .background(FolioTheme.card, in: RoundedRectangle(cornerRadius: FolioTheme.corner))
            }
        }
    }

    private var guide: some View {
        VStack(alignment: .leading, spacing: 0) {
            FolioInlineMessage(
                symbol: "lightbulb",
                title: "Ваш первый PDF",
                subtitle: "Добавьте файлы или сделайте скан. Затем расположите страницы в нужном порядке и нажмите «Создать PDF»."
            )
            Button("Скрыть подсказку") { guideDismissed = true }
                .font(.footnote.weight(.semibold))
                .buttonStyle(FolioQuietButtonStyle())
                .padding(.horizontal, 16)
        }
        .background(FolioTheme.card, in: RoundedRectangle(cornerRadius: FolioTheme.corner))
    }

    private var privacyLine: some View {
        Label("Документы обрабатываются на устройстве", systemImage: "lock.shield")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
    }
}
