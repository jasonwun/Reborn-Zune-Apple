import XCTest
import SwiftData
import CoreData
@testable import RebornZuneCore

@MainActor
final class PlaylistStoreTests: XCTestCase {
    private func makeStore() throws -> (PlaylistStore, ModelContext) {
        let container = try RebornZunePersistence.makeInMemoryContainer()
        let context = ModelContext(container)
        return (PlaylistStore(modelContext: context), context)
    }

    func testCreateTrimsNameAndAllowsDuplicateNames() throws {
        let (store, context) = try makeStore()

        let first = try store.createPlaylist(named: "  Late Night  ")
        let second = try store.createPlaylist(named: "Late Night")

        XCTAssertEqual(first.name, "Late Night")
        XCTAssertEqual(second.name, "Late Night")
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertEqual(try context.fetch(FetchDescriptor<StoredPlaylist>()).count, 2)
    }

    func testRenameTrimsAndDeleteCascadesOnlyItsEntries() throws {
        let (store, context) = try makeStore()
        let playlist = try store.createPlaylist(named: "Before")
        let retained = try store.createPlaylist(named: "Retained")
        context.insert(StoredPlaylistEntry(orderIndex: 0, musicID: "a", playlist: playlist))
        context.insert(StoredPlaylistEntry(orderIndex: 0, musicID: "b", playlist: retained))
        try context.save()

        try store.renamePlaylist(playlist, to: "  After  ")
        XCTAssertEqual(playlist.name, "After")
        XCTAssertThrowsError(try store.renamePlaylist(playlist, to: " \t "))
        XCTAssertEqual(playlist.name, "After")

        try store.deletePlaylist(playlist)

        XCTAssertEqual(try context.fetch(FetchDescriptor<StoredPlaylist>()).map(\.name), ["Retained"])
        XCTAssertEqual(try context.fetch(FetchDescriptor<StoredPlaylistEntry>()).map(\.musicID), ["b"])
    }

    func testDeletedPlaylistSnapshotRestoresIdentityEntriesAndOrder() throws {
        let (store, context) = try makeStore()
        let playlist = try store.createPlaylist(named: "Undo Delete")
        let trackID = UUID()
        _ = try store.addTracks([trackID.uuidString, UUID().uuidString], to: playlist)

        let deleted = try store.deletePlaylist(playlist)
        XCTAssertTrue(try context.fetch(FetchDescriptor<StoredPlaylist>()).isEmpty)

        try store.restorePlaylist(deleted)

        let restored = try XCTUnwrap(context.fetch(FetchDescriptor<StoredPlaylist>()).first)
        XCTAssertEqual(restored.id, playlist.id)
        XCTAssertEqual(restored.name, "Undo Delete")
        XCTAssertEqual(restored.createdAt, playlist.createdAt)
        XCTAssertEqual(store.orderedEntries(for: restored).map(\.orderIndex), [0, 1])
        XCTAssertEqual(store.orderedEntries(for: restored).first?.trackID, trackID)
    }

    func testAddTracksAppendsIndependentDuplicateEntriesWithStableIdentity() throws {
        let (store, _) = try makeStore()
        let playlist = try store.createPlaylist(named: "Duplicates")
        let firstID = UUID()
        let secondID = UUID()

        let added = try store.addTracks(
            [firstID.uuidString, secondID.uuidString, firstID.uuidString], to: playlist)

        XCTAssertEqual(added.map(\.trackID), [firstID, secondID, firstID])
        XCTAssertEqual(added.map(\.orderIndex), [0, 1, 2])
        XCTAssertEqual(Set(added.map(\.id)).count, 3)
        XCTAssertEqual(store.orderedEntries(for: playlist).map(\.id), added.map(\.id))
    }

    func testRemovingOneDuplicateEntryNormalizesOrder() throws {
        let (store, context) = try makeStore()
        let playlist = try store.createPlaylist(named: "Edit")
        let trackID = UUID().uuidString
        let otherID = UUID().uuidString
        let entries = try store.addTracks([trackID, trackID, otherID], to: playlist)

        try store.removeEntry(entries[1], from: playlist)

        let remaining = store.orderedEntries(for: playlist)
        XCTAssertEqual(remaining.map(\.id), [entries[0].id, entries[2].id])
        XCTAssertEqual(remaining.map(\.orderIndex), [0, 1])
        XCTAssertEqual(try context.fetch(FetchDescriptor<StoredPlaylistEntry>()).count, 2)
    }

    func testRemovedEntrySnapshotRestoresDuplicateRowAtOriginalPosition() throws {
        let (store, context) = try makeStore()
        let playlist = try store.createPlaylist(named: "Undo Remove")
        let trackID = UUID().uuidString
        let otherID = UUID().uuidString
        let entries = try store.addTracks([trackID, otherID, trackID], to: playlist)

        let removed = try store.removeEntry(entries[1], from: playlist)
        try store.restoreEntry(removed, to: playlist)

        let restored = store.orderedEntries(for: playlist)
        XCTAssertEqual(restored.map(\.id), entries.map(\.id))
        XCTAssertEqual(restored.map(\.resolvedTrackID), [trackID, otherID, trackID])
        XCTAssertEqual(restored.map(\.orderIndex), [0, 1, 2])
        XCTAssertEqual(try context.fetch(FetchDescriptor<StoredPlaylistEntry>()).count, 3)
    }

    func testReorderUsesEntryIdentityAndNormalizesOrder() throws {
        let (store, _) = try makeStore()
        let playlist = try store.createPlaylist(named: "Order")
        let entries = try store.addTracks(
            [UUID().uuidString, UUID().uuidString, UUID().uuidString], to: playlist)

        try store.moveEntry(entries[2], to: 0, in: playlist)

        let reordered = store.orderedEntries(for: playlist)
        XCTAssertEqual(reordered.map(\.id), [entries[2].id, entries[0].id, entries[1].id])
        XCTAssertEqual(reordered.map(\.orderIndex), [0, 1, 2])
    }

    func testAddNormalizesMalformedLegacyOrderWithDeterministicTieBreakers() throws {
        let (store, context) = try makeStore()
        let playlist = try store.createPlaylist(named: "Legacy")
        let addedAt = Date(timeIntervalSince1970: 100)
        let laterID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
        let earlierID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
        context.insert(StoredPlaylistEntry(id: laterID, orderIndex: 7, musicID: "later",
                                           addedAt: addedAt, playlist: playlist))
        context.insert(StoredPlaylistEntry(id: earlierID, orderIndex: 7, musicID: "earlier",
                                           addedAt: addedAt, playlist: playlist))
        try context.save()

        let added = try store.addTracks([UUID().uuidString], to: playlist)

        XCTAssertEqual(store.orderedEntries(for: playlist).map(\.musicID),
                       ["earlier", "later", added[0].musicID])
        XCTAssertEqual(store.orderedEntries(for: playlist).map(\.orderIndex), [0, 1, 2])
    }

    func testResolvedEntriesPreserveDuplicateRowsAndOmitMissingTracks() throws {
        let (store, _) = try makeStore()
        let playlist = try store.createPlaylist(named: "Resolve")
        let trackID = UUID()
        let entries = try store.addTracks(
            [trackID.uuidString, UUID().uuidString, trackID.uuidString], to: playlist)
        let track = Music(id: trackID.uuidString, url: URL(fileURLWithPath: "/tmp/song.m4a"),
                          title: "Song", artist: "Artist", albumArtist: "Artist",
                          albumTitle: "Album", year: nil, duration: 10, artworkData: nil)

        let resolved = store.resolvedEntries(for: playlist, tracks: [track])

        XCTAssertEqual(resolved.map(\.id), [entries[0].id, entries[2].id])
        XCTAssertEqual(resolved.map(\.track), [track, track])
    }

    func testVisibleMoveAfterUnresolvedEntryPersistsStorageOrder() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("playlist-visible-move-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appendingPathComponent("test.store")
        let unresolvedID = UUID()
        let aID = UUID()
        let bID = UUID()
        let playlistID = UUID()
        let entryIDs = [UUID(), UUID(), UUID()]

        do {
            let container = try RebornZunePersistence.makePersistentContainer(at: storeURL)
            let context = ModelContext(container)
            let store = PlaylistStore(modelContext: context)
            let playlist = StoredPlaylist(id: playlistID, name: "Filtered order")
            context.insert(playlist)
            for (index, trackID) in [unresolvedID, aID, bID].enumerated() {
                context.insert(StoredPlaylistEntry(
                    id: entryIDs[index], orderIndex: index, musicID: trackID.uuidString,
                    trackID: trackID, playlist: playlist))
            }
            try context.save()
            let tracks = [aID, bID].map { id in
                Music(id: id.uuidString, url: URL(fileURLWithPath: "/tmp/\(id).m4a"),
                      title: id.uuidString, artist: nil, albumArtist: nil, albumTitle: nil,
                      year: nil, duration: 60, artworkData: nil)
            }
            let resolved = store.resolvedEntries(for: playlist, tracks: tracks)
            let visibleDestination = try XCTUnwrap(PlaylistInsertionPolicy.keyboardDestination(
                sourceIndex: 0, itemCount: resolved.count, offset: 1))
            let storageDestination = try XCTUnwrap(PlaylistInsertionPolicy.storageDestination(
                visibleDestination: visibleDestination,
                visibleEntries: resolved,
                orderedEntries: store.orderedEntries(for: playlist)))

            try store.moveEntry(resolved[0].entry, to: storageDestination, in: playlist)

            XCTAssertEqual(store.orderedEntries(for: playlist).map(\.entryID),
                           [entryIDs[0], entryIDs[2], entryIDs[1]])
        }

        let reopened = try RebornZunePersistence.makePersistentContainer(at: storeURL)
        let context = ModelContext(reopened)
        let playlist = try XCTUnwrap(context.fetch(FetchDescriptor<StoredPlaylist>()).first)
        XCTAssertEqual(PlaylistStore(modelContext: context).orderedEntries(for: playlist).map(\.entryID),
                       [entryIDs[0], entryIDs[2], entryIDs[1]])
        XCTAssertTrue(FileManager.default.fileExists(atPath: storeURL.path))
    }

    func testAllUnresolvedEntriesProduceTheEmptyPlaylistPresentation() throws {
        let (store, _) = try makeStore()
        let playlist = try store.createPlaylist(named: "Unresolved")
        try store.addTracks([UUID().uuidString, UUID().uuidString], to: playlist)

        let resolved = store.resolvedEntries(for: playlist, tracks: [])

        XCTAssertTrue(resolved.isEmpty)
        XCTAssertNil(CollectionDetailPresentation.playlistMetadata(
            durations: resolved.map { $0.track.duration }))
        XCTAssertEqual(
            CollectionDetailPresentation.emptyPlaylistSentence,
            "Choose the first song for this playlist.")
    }

    func testPlaylistCardResolutionPreservesDuplicateTrackEntries() {
        let first = Music(id: "first", url: URL(fileURLWithPath: "/tmp/first.m4a"),
                          title: "First", artist: nil, albumArtist: nil, albumTitle: nil,
                          year: nil, duration: 60, artworkData: nil)
        let second = Music(id: "second", url: URL(fileURLWithPath: "/tmp/second.m4a"),
                           title: "Second", artist: nil, albumArtist: nil, albumTitle: nil,
                           year: nil, duration: 60, artworkData: nil)

        let tracks = PlaylistTrackResolution.orderedTracks(
            entryIDs: ["first", "first", "second"], availableTracks: [second, first])

        XCTAssertEqual(tracks.map(\.id), ["first", "first", "second"])
    }

    func testPlaylistPlaybackSnapshotsManualOrderAndSurvivesLaterEdits() throws {
        let (store, _) = try makeStore()
        let playlist = try store.createPlaylist(named: "Playback")
        let ids = [UUID(), UUID(), UUID()]
        let entries = try store.addTracks(ids.map(\.uuidString) + [ids[0].uuidString], to: playlist)
        let tracks = ids.map { id in
            Music(id: id.uuidString, url: URL(fileURLWithPath: "/tmp/\(id).m4a"),
                  title: id.uuidString, artist: nil, albumArtist: nil, albumTitle: nil,
                  year: nil, duration: 60, artworkData: nil)
        }
        let snapshot = store.resolvedEntries(for: playlist, tracks: tracks)
        let engine = PlaybackEngine()

        engine.setQueue(snapshot.map(\.track), startingAt: 2)
        try store.removeEntry(entries[0], from: playlist)
        try store.moveEntry(entries[3], to: 0, in: playlist)

        XCTAssertEqual(engine.currentItem?.id, ids[2].uuidString)
        XCTAssertEqual(engine.queue.map(\.id),
                       [ids[0].uuidString, ids[1].uuidString, ids[2].uuidString, ids[0].uuidString])
    }

    func testCardPlaybackResolutionFiltersUnresolvedAndPreservesDuplicateEntryIDs() throws {
        let (store, _) = try makeStore()
        let playlist = try store.createPlaylist(named: "Card playback")
        let trackID = UUID()
        let entries = try store.addTracks(
            [UUID().uuidString, trackID.uuidString, trackID.uuidString], to: playlist)
        let track = Music(
            id: trackID.uuidString, url: URL(fileURLWithPath: "/tmp/card.m4a"), title: "Card",
            artist: nil, albumArtist: nil, albumTitle: nil, year: nil,
            duration: 60, artworkData: nil)

        let resolved = PlaylistTrackResolution.resolvedEntries(
            entries: store.orderedEntries(for: playlist), availableTracks: [track])

        XCTAssertEqual(resolved.map(\.id), [entries[1].entryID, entries[2].entryID])
        let engine = PlaybackEngine()
        engine.setQueue(
            resolved.map(\.track), startingAt: 1, sourceEntryIDs: resolved.map(\.id))
        XCTAssertEqual(engine.currentEntryID, entries[2].entryID)
    }

    func testFilteredPlaylistBatchQueuePreservesResolvedEntryIDs() throws {
        let (store, _) = try makeStore()
        let playlist = try store.createPlaylist(named: "Filtered batch")
        let trackID = UUID()
        let entries = try store.addTracks(
            [UUID().uuidString, trackID.uuidString, trackID.uuidString], to: playlist)
        let track = Music(
            id: trackID.uuidString, url: URL(fileURLWithPath: "/tmp/batch.m4a"), title: "Batch",
            artist: nil, albumArtist: nil, albumTitle: nil, year: nil,
            duration: 60, artworkData: nil)
        let resolved = PlaylistTrackResolution.resolvedEntries(
            entries: store.orderedEntries(for: playlist), availableTracks: [track])
        let engine = PlaybackEngine()

        engine.playLater(resolved.map(\.track), sourceEntryIDs: resolved.map(\.id))

        XCTAssertEqual(resolved.map(\.id), [entries[1].entryID, entries[2].entryID])
        XCTAssertEqual(engine.currentSourceEntryID, entries[1].entryID)
        let firstQueueEntry = engine.currentEntryID
        engine.next()
        XCTAssertEqual(engine.currentSourceEntryID, entries[2].entryID)
        XCTAssertNotEqual(engine.currentEntryID, firstQueueEntry)
    }

    func testPlaylistPlaybackMarkerUsesSourceEntryIdentityForDuplicates() throws {
        let (store, _) = try makeStore()
        let playlist = try store.createPlaylist(named: "Playing duplicates")
        let trackID = UUID()
        let entries = try store.addTracks([trackID.uuidString, trackID.uuidString], to: playlist)
        let track = Music(
            id: trackID.uuidString, url: URL(fileURLWithPath: "/tmp/duplicate.m4a"),
            title: "Same", artist: nil, albumArtist: nil, albumTitle: nil,
            year: nil, duration: 60, artworkData: nil)
        let engine = PlaybackEngine()

        engine.setQueue(
            [track, track], startingAt: 1, sourceEntryIDs: entries.map(\.entryID))

        XCTAssertEqual(engine.currentEntryID, entries[1].entryID)
        XCTAssertEqual(entries.map { engine.currentEntryID == $0.entryID }, [false, true])
        engine.isShuffling = true
        XCTAssertEqual(engine.currentEntryID, entries[1].entryID)
        engine.isShuffling = false
        engine.previous()
        XCTAssertEqual(engine.currentEntryID, entries[0].entryID)
        XCTAssertEqual(entries.map { engine.currentEntryID == $0.entryID }, [true, false])
    }

    func testPlaylistPlaybackMarkerFallsBackOnlyForUniqueTrack() throws {
        let (store, _) = try makeStore()
        let trackID = UUID()
        let track = Music(
            id: trackID.uuidString, url: URL(fileURLWithPath: "/tmp/artist.m4a"),
            title: "Artist playback", artist: "Artist", albumArtist: "Artist", albumTitle: "Album",
            year: nil, duration: 60, artworkData: nil)
        let unique = try store.createPlaylist(named: "Unique")
        try store.addTracks([trackID.uuidString], to: unique)
        let uniqueEntries = store.resolvedEntries(for: unique, tracks: [track])
        let engine = PlaybackEngine()
        engine.setQueue([track])

        XCTAssertEqual(uniqueEntries.map {
            PlaylistPlaybackMarker.playingEntryID(
                entries: uniqueEntries,
                currentSourceEntryID: engine.currentSourceEntryID,
                currentTrackID: engine.currentItem?.id) == $0.id
        }, [true])

        let duplicates = try store.createPlaylist(named: "Duplicates")
        try store.addTracks([trackID.uuidString, trackID.uuidString], to: duplicates)
        let duplicateEntries = store.resolvedEntries(for: duplicates, tracks: [track])
        XCTAssertEqual(duplicateEntries.map {
            PlaylistPlaybackMarker.playingEntryID(
                entries: duplicateEntries,
                currentSourceEntryID: engine.currentSourceEntryID,
                currentTrackID: engine.currentItem?.id) == $0.id
        }, [false, false])

        engine.setQueue(
            [track, track], startingAt: 1, sourceEntryIDs: duplicateEntries.map(\.id))
        XCTAssertEqual(duplicateEntries.map {
            PlaylistPlaybackMarker.playingEntryID(
                entries: duplicateEntries,
                currentSourceEntryID: engine.currentSourceEntryID,
                currentTrackID: engine.currentItem?.id) == $0.id
        }, [false, true])
    }

    func testAlbumAndSourcePlaylistGroupsAppendInTheirDisplayOrder() throws {
        let (store, _) = try makeStore()
        let ids = [UUID(), UUID(), UUID()]
        let unordered = [
            Music(id: ids[0].uuidString, url: URL(fileURLWithPath: "/tmp/c.m4a"), title: "C",
                  artist: "Artist", albumArtist: "Artist", albumTitle: "Album", year: nil,
                  trackNumber: 3, duration: 60, artworkData: nil),
            Music(id: ids[1].uuidString, url: URL(fileURLWithPath: "/tmp/a.m4a"), title: "A",
                  artist: "Artist", albumArtist: "Artist", albumTitle: "Album", year: nil,
                  trackNumber: 1, duration: 60, artworkData: nil),
            Music(id: ids[2].uuidString, url: URL(fileURLWithPath: "/tmp/b.m4a"), title: "B",
                  artist: "Artist", albumArtist: "Artist", albumTitle: "Album", year: nil,
                  trackNumber: 2, duration: 60, artworkData: nil),
        ]
        let album = try XCTUnwrap(LibraryGrouping.albums(from: unordered).first)
        let source = try store.createPlaylist(named: "Source")
        try store.addTracks([ids[2].uuidString, ids[0].uuidString, ids[2].uuidString], to: source)
        let destination = try store.createPlaylist(named: "Destination")

        try store.addTracks(album.tracks.map(\.id), to: destination)
        let sourceTracks = store.resolvedEntries(for: source, tracks: unordered).map(\.track)
        try store.addTracks(sourceTracks.map(\.id), to: destination)

        XCTAssertEqual(store.orderedEntries(for: destination).map(\.resolvedTrackID),
                       [ids[1].uuidString, ids[2].uuidString, ids[0].uuidString,
                        ids[2].uuidString, ids[0].uuidString, ids[2].uuidString])
    }

    func testStableEntryAndTrackReferencesSurviveRelaunch() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("playlist-relaunch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appendingPathComponent("test.store")
        let playlistID = UUID()
        let trackID = UUID()
        let entryID = UUID()

        do {
            let container = try RebornZunePersistence.makePersistentContainer(at: storeURL)
            let context = ModelContext(container)
            let playlist = StoredPlaylist(id: playlistID, name: "Persistent")
            context.insert(playlist)
            context.insert(StoredPlaylistEntry(id: entryID, orderIndex: 0,
                                               musicID: trackID.uuidString,
                                               trackID: trackID, playlist: playlist))
            try context.save()
        }

        let container = try RebornZunePersistence.makePersistentContainer(at: storeURL)
        let context = ModelContext(container)
        let playlist = try XCTUnwrap(context.fetch(FetchDescriptor<StoredPlaylist>()).first)
        let entries = PlaylistStore(modelContext: context).orderedEntries(for: playlist)
        XCTAssertEqual(playlist.id, playlistID)
        XCTAssertEqual(entries.map(\.id), [entryID])
        XCTAssertEqual(entries.map(\.trackID), [trackID])
    }

    func testLegacyEntryWithoutIDMigratesAndReceivesStableBackfilledID() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("playlist-legacy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appendingPathComponent("legacy.store")
        let playlistID = UUID()
        let trackID = UUID()
        try writeLegacyStoreWithoutEntryID(
            at: storeURL, playlistID: playlistID, trackID: trackID)

        let container = try RebornZunePersistence.makePersistentContainer(at: storeURL)
        let context = ModelContext(container)
        let entry = try XCTUnwrap(context.fetch(FetchDescriptor<StoredPlaylistEntry>()).first)
        let migratedID = try XCTUnwrap(entry.id as UUID?)
        XCTAssertEqual(entry.trackID, trackID)
        XCTAssertEqual(entry.playlist?.id, playlistID)

        let relaunched = try RebornZunePersistence.makePersistentContainer(at: storeURL)
        let relaunchedEntry = try XCTUnwrap(ModelContext(relaunched).fetch(
            FetchDescriptor<StoredPlaylistEntry>()).first)
        XCTAssertEqual(relaunchedEntry.id, migratedID)
    }

    func testCreateRejectsWhitespaceOnlyNameWithoutSaving() throws {
        let (store, context) = try makeStore()

        XCTAssertThrowsError(try store.createPlaylist(named: " \n\t ")) { error in
            XCTAssertEqual(error as? PlaylistStoreError, .emptyName)
        }
        XCTAssertTrue(try context.fetch(FetchDescriptor<StoredPlaylist>()).isEmpty)
    }

    private func writeLegacyStoreWithoutEntryID(
        at url: URL, playlistID: UUID, trackID: UUID
    ) throws {
        let playlist = NSEntityDescription()
        playlist.name = "StoredPlaylist"
        playlist.managedObjectClassName = "NSManagedObject"
        let entry = NSEntityDescription()
        entry.name = "StoredPlaylistEntry"
        entry.managedObjectClassName = "NSManagedObject"

        func attribute(_ name: String, _ type: NSAttributeType, optional: Bool = false) -> NSAttributeDescription {
            let attribute = NSAttributeDescription()
            attribute.name = name
            attribute.attributeType = type
            attribute.isOptional = optional
            return attribute
        }
        let playlistIDAttribute = attribute("id", .UUIDAttributeType)
        let name = attribute("name", .stringAttributeType)
        let createdAt = attribute("createdAt", .dateAttributeType)
        let orderIndex = attribute("orderIndex", .integer64AttributeType)
        let musicID = attribute("musicID", .stringAttributeType)
        let trackIDAttribute = attribute("trackID", .UUIDAttributeType, optional: true)
        let addedAt = attribute("addedAt", .dateAttributeType)
        let entries = NSRelationshipDescription()
        entries.name = "entries"
        entries.destinationEntity = entry
        entries.maxCount = 0
        entries.deleteRule = .cascadeDeleteRule
        let owner = NSRelationshipDescription()
        owner.name = "playlist"
        owner.destinationEntity = playlist
        owner.maxCount = 1
        owner.isOptional = true
        entries.inverseRelationship = owner
        owner.inverseRelationship = entries
        playlist.properties = [playlistIDAttribute, name, createdAt, entries]
        entry.properties = [orderIndex, musicID, trackIDAttribute, addedAt, owner]

        let model = NSManagedObjectModel()
        model.entities = [playlist, entry]
        let container = NSPersistentContainer(name: "Legacy", managedObjectModel: model)
        let description = NSPersistentStoreDescription(url: url)
        description.type = NSSQLiteStoreType
        container.persistentStoreDescriptions = [description]
        var loadError: Error?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError { throw loadError }
        let context = container.viewContext
        let storedPlaylist = NSEntityDescription.insertNewObject(
            forEntityName: "StoredPlaylist", into: context)
        storedPlaylist.setValue(playlistID, forKey: "id")
        storedPlaylist.setValue("Legacy", forKey: "name")
        storedPlaylist.setValue(Date(timeIntervalSince1970: 100), forKey: "createdAt")
        let storedEntry = NSEntityDescription.insertNewObject(
            forEntityName: "StoredPlaylistEntry", into: context)
        storedEntry.setValue(0, forKey: "orderIndex")
        storedEntry.setValue(trackID.uuidString, forKey: "musicID")
        storedEntry.setValue(trackID, forKey: "trackID")
        storedEntry.setValue(Date(timeIntervalSince1970: 100), forKey: "addedAt")
        storedEntry.setValue(storedPlaylist, forKey: "playlist")
        try context.save()
    }
}
