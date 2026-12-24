import SwiftUI

@MainActor
public enum ResonantDetailRouteResolver {
    public static func album(
        id: String,
        resolved: [String: Album],
        library: ResonantLibrary
    ) -> Album? {
        guard !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        if let album = resolved[id] { return album }
        let matches = library.albums.filter { $0.id == id || $0.title == id }
        return matches.count == 1 ? matches[0] : nil
    }

    public static func completeAlbum(
        _ candidate: Album,
        resolved: [String: Album],
        library: ResonantLibrary
    ) -> Album {
        guard candidate.tracks.isEmpty else { return candidate }
        return album(id: candidate.id, resolved: resolved, library: library) ?? candidate
    }

    public static func artist(
        name: String,
        resolved: [String: Artist],
        library: ResonantLibrary
    ) -> Artist? {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        if let artist = resolved[name] { return artist }
        let matches = library.artists.filter { $0.name == name }
        return matches.count == 1 ? matches[0] : nil
    }

    public static func artistReference(
        name: String,
        resolved: [String: Artist],
        library: ResonantLibrary
    ) -> Artist {
        artist(name: name, resolved: resolved, library: library)
            ?? Artist(id: Artist.makeID(name: name), name: name, albums: [])
    }
}

@MainActor
@Observable
public final class ResonantRouter {
    public enum Route: Equatable, Hashable, Sendable {
        case home
        case albums
        case playlists
        case artists
        case search
        case album(String)        // album id
        case playlist(String)     // playlist id
        case artist(String)       // artist name
        case genre(String)        // exact genre name
        case nowPlaying

        public var pivot: Route? {
            switch self {
            case .home, .albums, .playlists, .artists, .search:
                return self
            case .album:    return .albums
            case .playlist: return .playlists
            case .artist:   return .artists
            case .genre:    return .search
            case .nowPlaying: return nil
            }
        }

        public var label: String {
            switch self {
            case .home:       return "Home"
            case .albums:     return "Albums"
            case .playlists:  return "Playlists"
            case .artists:    return "Artists"
            case .search:     return "Search"
            case .album:      return "Album"
            case .playlist:   return "Playlist"
            case .artist:     return "Artist"
            case .genre:      return "Genre"
            case .nowPlaying: return "Now Playing"
            }
        }
    }

    public private(set) var route: Route = .home
    /// Changes on every explicit Search-focus command, including repeated Cmd-F.
    public private(set) var searchFocusRequestID: UInt = 0
    public private(set) var handledSearchFocusRequestID: UInt = 0
    public private(set) var homeFocusRequestID: UInt = 0
    public private(set) var playlistFocusRequestID: UInt = 0
    public var homePanorama = ResonantPanoramaState(panelCount: 0)
    #if DEBUG
    public var hasAppliedDebugHomePanel = false
    #endif
    public var albumsSort: AlbumsScreen.AlbumSort = .title
    public var albumsScrollPosition = ScrollPosition()
    public var albumsScrollOffset: CGFloat = 0
    private var albumsRestorationOffset: CGFloat?
    private var albumDetailStates: [String: AlbumDetailState] = [:]
    private var artistDetailStates: [String: ArtistDetailState] = [:]
    private var playlistDetailStates: [String: PlaylistDetailState] = [:]
    @ObservationIgnored public weak var searchController: LibrarySearchController?
    private struct HistoryEntry {
        let route: Route
        let albumState: AlbumDetailState?
        let artistState: ArtistDetailState?
        let playlistState: PlaylistDetailState?
    }
    private var history: [HistoryEntry] = []
    private var forwardHistory: [HistoryEntry] = []
    private let historyMax = 50
    private var navigationRevision: UInt = 0
    private var detailRequestSerial: UInt = 0

    public struct DetailNavigationRequest: Equatable, Sendable {
        fileprivate let serial: UInt
        fileprivate let navigationRevision: UInt
    }

    public init(initial: Route? = nil) {
        if let r = initial { route = r }
    }

    /// Parse `REBORN_ZUNE_DEBUG_INITIAL_ROUTE` for screenshot harness use.
    /// Supported: `home / albums / playlists / artists / search / nowPlaying`
    /// plus `album:<id> / playlist:<id> / artist:<name> / genre:<name>`.
    public static func envInitialRoute() -> Route? {
        guard let raw = ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_INITIAL_ROUTE"] else {
            return nil
        }
        return parse(raw)
    }

    /// Parse a route string in the `envInitialRoute` format. Also used by
    /// the `REBORN_ZUNE_DEBUG_AUTO_NAV` perf hook.
    public static func parse(_ raw: String) -> Route? {
        let parts = raw.split(separator: ":", maxSplits: 1).map(String.init)
        switch parts.first {
        case "home":       return .home
        case "albums":     return .albums
        case "playlists":  return .playlists
        case "artists":    return .artists
        case "search":     return .search
        case "nowPlaying": return .nowPlaying
        case "album":      return parts.count > 1 ? .album(parts[1]) : .albums
        case "playlist":   return parts.count > 1 ? .playlist(parts[1]) : .playlists
        case "artist":     return parts.count > 1 ? .artist(parts[1]) : .artists
        case "genre":      return parts.count > 1 ? .genre(parts[1]) : .search
        default:           return nil
        }
    }

    public var canGoBack: Bool {
        if route == .search, searchController?.mode != .grouped, searchController != nil {
            return true
        }
        return !history.isEmpty || route == .nowPlaying
    }
    public var canGoForward: Bool { !forwardHistory.isEmpty }
    public var backLabel: String? {
        if route == .search, searchController?.mode != .grouped, searchController != nil {
            return "Search Results"
        }
        return history.last?.route.label
    }
    public var forwardLabel: String? { forwardHistory.last?.route.label }
    public var activePivot: Route? { route.pivot }

    public func go(_ next: Route) {
        guard next != route else { return }
        let current = historyEntry(for: route)
        if case .album(let id) = next {
            albumDetailStates[id] = AlbumDetailState()
        }
        if case .artist(let name) = next {
            artistDetailStates[name] = ArtistDetailState()
        }
        if case .playlist(let id) = next {
            playlistDetailStates[id] = PlaylistDetailState()
        }
        PerfProbe.mark("route.go.\(next.label)")
        history.append(current)
        if history.count > historyMax {
            history.removeFirst(history.count - historyMax)
        }
        route = next
        navigationRevision &+= 1
        forwardHistory.removeAll()
    }

    /// Open Search and ask its field to take focus, even when already selected.
    public func focusSearch() {
        go(.search)
        searchFocusRequestID &+= 1
    }

    public func markSearchFocusRequestHandled() {
        handledSearchFocusRequestID = searchFocusRequestID
    }

    public func requestHomeFocus() {
        homeFocusRequestID &+= 1
    }

    public func requestPlaylistFocus() {
        playlistFocusRequestID &+= 1
    }

    public func back() {
        if route == .search, let searchController, searchController.mode != .grouped {
            searchController.backToResults()
            navigationRevision &+= 1
            return
        }
        if let prev = history.popLast() {
            forwardHistory.append(historyEntry(for: route))
            if forwardHistory.count > historyMax {
                forwardHistory.removeFirst(forwardHistory.count - historyMax)
            }
            restore(prev)
            if route == .home { requestHomeFocus() }
            navigationRevision &+= 1
        } else if route == .nowPlaying {
            route = .home
            navigationRevision &+= 1
        }
    }

    public func forward() {
        guard let next = forwardHistory.popLast() else { return }
        history.append(historyEntry(for: route))
        if history.count > historyMax {
            history.removeFirst(history.count - historyMax)
        }
        restore(next)
        navigationRevision &+= 1
    }

    private func historyEntry(for route: Route) -> HistoryEntry {
        switch route {
        case .album(let id):
            return HistoryEntry(
                route: route, albumState: albumDetailState(for: id),
                artistState: nil, playlistState: nil)
        case .artist(let name):
            return HistoryEntry(
                route: route, albumState: nil,
                artistState: artistDetailState(for: name), playlistState: nil)
        case .playlist(let id):
            return HistoryEntry(
                route: route, albumState: nil, artistState: nil,
                playlistState: playlistDetailState(for: id))
        default:
            return HistoryEntry(route: route, albumState: nil, artistState: nil, playlistState: nil)
        }
    }

    private func restore(_ entry: HistoryEntry) {
        route = entry.route
        if case .album(let id) = entry.route, let state = entry.albumState {
            albumDetailStates[id] = state
        }
        if case .artist(let name) = entry.route, let state = entry.artistState {
            artistDetailStates[name] = state
        }
        if case .playlist(let id) = entry.route, let state = entry.playlistState {
            playlistDetailStates[id] = state
        }
    }

    public func beginDetailNavigation() -> DetailNavigationRequest {
        detailRequestSerial &+= 1
        return DetailNavigationRequest(
            serial: detailRequestSerial, navigationRevision: navigationRevision)
    }

    public func albumDetailState(for albumID: String) -> AlbumDetailState {
        albumDetailStates[albumID] ?? AlbumDetailState()
    }

    public func updateAlbumDetailState(
        for albumID: String,
        update: (inout AlbumDetailState) -> Void
    ) {
        var state = albumDetailState(for: albumID)
        update(&state)
        albumDetailStates[albumID] = state
    }

    public func artistDetailState(for artistName: String) -> ArtistDetailState {
        artistDetailStates[artistName] ?? ArtistDetailState()
    }

    public func updateArtistDetailState(
        for artistName: String,
        update: (inout ArtistDetailState) -> Void
    ) {
        var state = artistDetailState(for: artistName)
        update(&state)
        artistDetailStates[artistName] = state
    }

    public func playlistDetailState(for playlistID: String) -> PlaylistDetailState {
        playlistDetailStates[playlistID] ?? PlaylistDetailState()
    }

    public func updatePlaylistDetailState(
        for playlistID: String,
        update: (inout PlaylistDetailState) -> Void
    ) {
        var state = playlistDetailState(for: playlistID)
        update(&state)
        playlistDetailStates[playlistID] = state
    }

    public func preserveAlbumsScrollPosition() {
        albumsRestorationOffset = albumsScrollOffset
    }

    public func consumeAlbumsRestorationOffset() -> CGFloat? {
        defer { albumsRestorationOffset = nil }
        return albumsRestorationOffset
    }

    public func isCurrentDetailNavigation(_ request: DetailNavigationRequest) -> Bool {
        request.serial == detailRequestSerial && request.navigationRevision == navigationRevision
    }
}
