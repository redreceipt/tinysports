import SwiftUI

/// The pager owns its visual position. The scores store is told to refresh
/// after scrolling settles, never while the finger is dragging.
struct ScoreboardPager<Page: View>: View {
    typealias Filter = ScoresStore.Filter

    @Binding var position: Filter
    let commit: (Filter) -> Void
    @ViewBuilder let page: (Filter) -> Page

    var body: some View {
        if #available(iOS 18.0, watchOS 11.0, *) {
            scrollPager
        } else {
            legacyPager
        }
    }

    @available(iOS 18.0, watchOS 11.0, *)
    private var scrollPager: some View {
        GeometryReader { geometry in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(Filter.ordered, id: \.self) { filter in
                        page(filter)
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .id(filter)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: scrollPosition)
            .onScrollPhaseChange { _, phase in
                if phase == .idle { commit(position) }
            }
        }
    }

    private var scrollPosition: Binding<Filter?> {
        Binding(get: { position }, set: { if let page = $0 { position = page } })
    }

    private var legacyPager: some View {
        TabView(selection: $position) {
            ForEach(Filter.ordered, id: \.self) { filter in
                page(filter)
                    .tag(filter)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .task(id: position) {
            let selected = position
            do {
                // Older OS versions have no scroll phase callback.
                try await Task.sleep(for: .milliseconds(350))
                commit(selected)
            } catch {
                // A newer selection cancels this task.
            }
        }
    }
}
