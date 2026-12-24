package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.local.OfflineStore
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.ArtworkKind
import gg.hydralauncher.mobile.core.model.ArtworkOption
import gg.hydralauncher.mobile.core.model.CollectionResult
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.ProfileLibraryPlatform
import gg.hydralauncher.mobile.core.model.ProfileLibrarySort
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.Relation
import gg.hydralauncher.mobile.core.model.ReportReason
import gg.hydralauncher.mobile.core.network.createHydraApi
import gg.hydralauncher.mobile.core.network.model.LibraryGameDto
import java.util.Collections
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.builtins.ListSerializer
import mockwebserver3.Dispatcher
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import mockwebserver3.RecordedRequest
import okhttp3.OkHttpClient
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** The signed-in repositories against a fake Hydra API. */
class AccountRepositoriesTest {

    private val server = MockWebServer()
    private val requests = Collections.synchronizedList(mutableListOf<RecordedRequest>())

    /** `METHOD /path`, or `METHOD /path?shop=x` for one shop, → response; anything else is a 404. */
    private val routes = Collections.synchronizedMap(mutableMapOf<String, MockResponse>())

    private val SignedIn = TestSession(signedIn = true)

    private val scope = CoroutineScope(Dispatchers.Unconfined)
    private val offline = testOfflineStore()
    private val network = TestNetwork()
    private val api by lazy { createHydraApi(OkHttpClient(), server.url("/").toString()) }

    @Before
    fun setUp() {
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                requests += request
                val key = "${request.method} ${request.url.encodedPath}"
                val shop = request.url.queryParameter("shop")?.let { "?shop=$it" }.orEmpty()
                return routes[key + shop] ?: routes[key]
                    ?: MockResponse.Builder().code(404).body("""{"message":"not-found"}""").build()
            }
        }
        server.start()
    }

    @After
    fun tearDown() = server.close()

    private fun json(body: String, code: Int = 200) = MockResponse.Builder().code(code).body(body).build()
    private fun empty(code: Int = 200) = MockResponse.Builder().code(code).build()
    private fun sent(method: String, path: String) = requests.filter { it.method == method && it.url.encodedPath == path }

    private fun <T> eventually(block: suspend () -> T): T = runBlocking { withTimeout(5_000) { block() } }

    private val me = """{"id":"Me000001","displayName":"Night Owl","profileVisibility":"FRIENDS",
        "subscription":{"expiresAt":"2999-01-01T23:59:59.999Z","plan":{"type":"Cloud"}}}"""

    private fun game(objectId: String, shop: String = "steam", source: String = "hydra", favorite: Boolean = false) =
        """{"objectId":"$objectId","shop":"$shop","source":"$source","title":"Game $objectId","playTimeInSeconds":7260,
            "lastTimePlayed":"2026-09-01T10:00:00.000Z","achievementCount":40,"unlockedAchievementCount":12,
            "isFavorite":$favorite,"collectionIds":["Col00001"]}"""

    @Test
    fun libraryLoadsEveryPageAndMapsEntries() {
        val steamImport = """{"id":"Rem00009","objectId":"9","shop":"steam","title":"Imported","hasActiveSteamImport":true,
            "isPinned":true,"hasManuallyUpdatedPlaytime":true,"playTimeInSeconds":999999,
            "runtimeByPlatform":{"hydra":3600,"steam":7200},"customLibraryImageUrl":"https://img/custom.png",
            "coverImageUrl":"https://img/cover.png"}"""
        val classic = """{"objectId":"77","shop":"launchbox","title":"Patapon","platform":"Sony PSP"}"""
        routes["GET /profile/games"] = json("[" + (1..3).joinToString(",") { game("$it") } + "," + steamImport + "]")
        routes["GET /profile/games?shop=launchbox"] = json("[$classic]")
        routes["GET /profile/games/collections"] = json("""[{"id":"Col00001","name":"Soulslikes","gamesCount":1}]""")
        val library = NetworkLibraryRepository(api, SignedIn, scope, OkHttpClient(), offline, network)

        val games = eventually { library.games.first { it.isNotEmpty() } }

        assertEquals(5, games.size)
        val first = games.first()
        assertEquals("steam:1", first.game.id)
        assertEquals(121, first.playtimeMinutes)
        assertEquals(12, first.achievementsUnlocked)
        assertEquals(setOf("Col00001"), first.collectionIds)
        assertFalse(first.hasSteamImport || first.isClassic || first.isPinned)
        val imported = games[3]
        // The per-platform split replaces playTimeInSeconds, like the desktop.
        assertEquals(180, imported.playtimeMinutes)
        assertEquals(120, imported.steamPlaytimeMinutes)
        assertEquals(60, imported.hydraPlaytimeMinutes)
        assertTrue(imported.hasSteamImport && imported.isPinned && imported.hasManuallyUpdatedPlaytime)
        assertEquals("Rem00009", imported.remoteId)
        assertEquals("https://img/custom.png", imported.game.coverUrl)
        assertEquals("https://img/cover.png", imported.defaultArtwork.cover)
        val patapon = games.last()
        assertTrue(patapon.isClassic)
        assertEquals("Sony PSP", patapon.platform)
        assertEquals("Soulslikes", eventually { library.collections.first { it.isNotEmpty() } }.single().name)
        // Classics (launchbox) are only listed when asked for, one shop per call.
        assertEquals(setOf(null, "launchbox"), sent("GET", "/profile/games").map { it.url.queryParameter("shop") }.toSet())
    }

    @Test
    fun addingSendsTheKeysTheApiRequiresEvenWhenNull() {
        routes["GET /profile/games"] = json("[]")
        routes["POST /profile/games"] = empty(201)
        val library = NetworkLibraryRepository(api, SignedIn, scope, OkHttpClient(), offline, network)
        // Collections load last; after that the initial (empty) library can't overwrite the add.
        eventually { while (sent("GET", "/profile/games/collections").isEmpty()) delay(10) }

        eventually { library.addToLibrary(Game(id = "steam:400", title = "Portal", coverUrl = "")) }

        assertEquals(listOf("steam:400"), library.games.value.map { it.game.id })
        assertEquals(
            """{"objectId":"400","shop":"steam","playTimeInMilliseconds":0,"lastTimePlayed":null}""",
            sent("POST", "/profile/games").single().body?.utf8(),
        )
    }

    @Test
    fun refusedEditsAreRolledBack() {
        routes["GET /profile/games"] = json("[" + game("1") + "]")
        routes["GET /profile/games?shop=launchbox"] = json("[]")
        routes["PUT /profile/games/steam/1/favorite"] = json("""{"message":"boom"}""", code = 500)
        routes["POST /profile/games"] = json("""{"message":"boom"}""", code = 500)
        val library = NetworkLibraryRepository(api, SignedIn, scope, OkHttpClient(), offline, network)
        eventually { library.games.first { it.isNotEmpty() } }

        eventually { library.toggleFavorite("steam:1") }
        eventually { library.addToLibrary(Game(id = "steam:2", title = "Two", coverUrl = "")) }

        assertFalse(library.games.value.single().isFavorite)
        assertEquals(listOf("steam:1"), library.games.value.map { it.game.id })
    }

    @Test
    fun createdCollectionIsReturned() {
        routes["GET /profile/games"] = json("[]")
        routes["POST /profile/games/collections"] = json("""{"id":"Col00002","name":"Roguelikes","gamesCount":0}""")
        val library = NetworkLibraryRepository(api, SignedIn, scope, OkHttpClient(), offline, network)
        eventually { while (sent("GET", "/profile/games/collections").isEmpty()) delay(10) }

        val created = eventually { library.createCollection(" Roguelikes ") }

        assertEquals("Col00002", (created as CollectionResult.Saved).collection.id)
        assertEquals(listOf("Roguelikes"), eventually { library.collections.first() }.map { it.name })
        assertEquals("""{"name":"Roguelikes"}""", sent("POST", "/profile/games/collections").single().body?.utf8())

        routes["POST /profile/games/collections"] = json("""{"message":"boom"}""", code = 500)
        assertEquals(CollectionResult.Failed, eventually { library.createCollection("Metroidvanias") })
        routes["POST /profile/games/collections"] = json("""{"message":"game/collection-limit-reached"}""", code = 400)
        assertEquals(CollectionResult.LimitReached, eventually { library.createCollection("Metroidvanias") })
        routes["POST /profile/games/collections"] = json("""{"message":"game/collection-name-already-in-use"}""", code = 409)
        assertEquals(CollectionResult.NameInUse, eventually { library.createCollection("roguelikes") })
    }

    @Test
    fun collectionsCanBeRenamedAndDeleted() {
        routes["GET /profile/games"] = json("[" + game("1") + "]")
        routes["GET /profile/games?shop=launchbox"] = json("[]")
        routes["GET /profile/games/collections"] = json("""[{"id":"Col00001","name":"Soulslikes","gamesCount":1}]""")
        routes["PUT /profile/games/collections/Col00001"] = empty()
        routes["DELETE /profile/games/collections/Col00001"] = json("""{"message":"boom"}""", code = 500)
        val library = NetworkLibraryRepository(api, SignedIn, scope, OkHttpClient(), offline, network)
        eventually { library.collections.first { it.isNotEmpty() } }

        val renamed = eventually { library.renameCollection("Col00001", " Metroidvanias ") }

        assertEquals("Metroidvanias", (renamed as CollectionResult.Saved).collection.name)
        assertEquals("""{"name":"Metroidvanias"}""", sent("PUT", "/profile/games/collections/Col00001").single().body?.utf8())
        assertEquals(listOf("Metroidvanias"), eventually { library.collections.first() }.map { it.name })

        // A refused delete puts the collection and the games' membership back.
        assertFalse(eventually { library.deleteCollection("Col00001") })
        assertEquals(setOf("Col00001"), library.games.value.single().collectionIds)

        routes["DELETE /profile/games/collections/Col00001"] = empty()
        assertTrue(eventually { library.deleteCollection("Col00001") })
        assertTrue(eventually { library.collections.first() }.isEmpty())
        assertTrue(library.games.value.single().collectionIds.isEmpty())
    }

    @Test
    fun pinPlaytimeAndAchievementEditsReachTheApi() {
        routes["GET /profile/games"] = json(
            """[{"id":"Rem00001","objectId":"1","shop":"steam","title":"One","hasActiveSteamImport":false,
                "runtimeByPlatform":{"hydra":6000,"steam":1200},"achievementCount":10,"unlockedAchievementCount":4}]""",
        )
        routes["GET /profile/games?shop=launchbox"] = json("[]")
        routes["PUT /profile/games/steam/1/pin"] = json("""{"pinnedDate":"2026-09-29T10:00:00.000Z"}""")
        routes["PUT /profile/games/steam/1/playtime"] = empty()
        routes["DELETE /profile/games/steam/1/playtime"] = empty()
        routes["DELETE /profile/games/achievements/Rem00001"] = empty()
        val library = NetworkLibraryRepository(api, SignedIn, scope, OkHttpClient(), offline, network)
        eventually { library.games.first { it.isNotEmpty() } }

        assertTrue(eventually { library.setPinned("steam:1", pinned = true) })
        assertTrue(library.games.value.single().isPinned)

        assertTrue(eventually { library.updatePlaytime("steam:1", hydraMinutes = 150) })
        assertEquals("""{"playTimeInSeconds":9000}""", sent("PUT", "/profile/games/steam/1/playtime").single().body?.utf8())
        with(library.games.value.single()) {
            // Steam's 20 minutes stay on top of the new Hydra time.
            assertEquals(170, playtimeMinutes)
            assertTrue(hasManuallyUpdatedPlaytime)
        }

        assertTrue(eventually { library.resetPlaytime("steam:1") })
        with(library.games.value.single()) {
            assertEquals(20, playtimeMinutes)
            assertFalse(hasManuallyUpdatedPlaytime)
        }

        assertTrue(eventually { library.resetAchievements("steam:1") })
        assertEquals(0, library.games.value.single().achievementsUnlocked)
        assertEquals(1, sent("DELETE", "/profile/games/achievements/Rem00001").size)

        // Refused: the pin comes back off.
        routes["PUT /profile/games/steam/1/unpin"] = json("""{"message":"boom"}""", code = 500)
        assertFalse(eventually { library.setPinned("steam:1", pinned = false) })
        assertTrue(library.games.value.single().isPinned)
    }

    /** Control in both linked libraries, and Alan Wake 2 only on Epic. */
    private val storeCopies = """[
        {"id":"RemSteam","objectId":"870780","shop":"steam","source":"steam","title":"Control","canonicalId":"Can00001",
         "catalogueGame":{"shop":"steam","objectId":"870780"},"hasActiveSteamImport":true,"collectionIds":["Col00001"],
         "runtimeByPlatform":{"hydra":0,"steam":50400,"epic":0},"achievementCount":67,"unlockedAchievementCount":31,
         "coverImageUrl":"https://img/control-steam.png"},
        {"id":"RemEpic","objectId":"calluna:item1","shop":"epic","source":"epic","title":"Control Epic","canonicalId":"Can00001",
         "catalogueGame":{"shop":"steam","objectId":"870780"},"hasActiveEpicImport":true,"isFavorite":true,"isPinned":true,
         "collectionIds":["Col00002"],"runtimeByPlatform":{"hydra":0,"steam":0,"epic":28200},"achievementCount":67,
         "unlockedAchievementCount":9,"lastTimePlayed":"2026-10-20T10:00:00.000Z","customLibraryImageUrl":"https://img/mine.png"},
        {"id":"RemAw2","objectId":"ns:aw2","shop":"epic","source":"epic","title":"Alan Wake 2","hasActiveEpicImport":true,
         "runtimeByPlatform":{"hydra":10800,"steam":0,"epic":34200}}
    ]"""

    @Test
    fun epicPlaytimeCountsAndStoreCopiesShareOneCard() {
        routes["GET /profile/games"] = json(storeCopies)
        routes["GET /profile/games?shop=launchbox"] = json("[]")
        val library = NetworkLibraryRepository(api, SignedIn, scope, OkHttpClient(), offline, network)

        val games = eventually { library.games.first { it.isNotEmpty() } }

        assertEquals(listOf("steam:870780", "epic:ns:aw2"), games.map { it.game.id })
        with(games.first()) {
            // Steam's copy runs the card; the Epic copy joins it.
            assertEquals(listOf("steam:870780", "epic:calluna:item1"), memberIds)
            assertEquals("Control", game.title)
            assertEquals(840 + 470, playtimeMinutes)
            assertEquals(840, steamPlaytimeMinutes)
            assertEquals(470, epicPlaytimeMinutes)
            assertEquals(0, hydraPlaytimeMinutes)
            assertEquals(31, achievementsUnlocked)
            assertEquals("RemSteam", remoteId)
            assertTrue(isFavorite && isPinned && hasSteamImport && hasEpicImport)
            assertEquals(setOf("Col00001", "Col00002"), collectionIds)
            assertEquals("https://img/mine.png", game.coverUrl)
            assertEquals("https://img/control-steam.png", defaultArtwork.cover)
            assertTrue(lastPlayedAt != null)
        }
        with(games.last()) {
            assertEquals(750, playtimeMinutes)
            assertEquals(570, epicPlaytimeMinutes)
            assertEquals(180, hydraPlaytimeMinutes)
            assertTrue(hasEpicImport && !hasSteamImport)
        }
        // The Epic copy's own id still finds the card, e.g. from its game page.
        assertTrue(eventually { library.isInLibrary("epic:calluna:item1").first() })
    }

    @Test
    fun wholeGameEditsReachEveryCopyAndPlaytimeEditsOnlyTheMainOne() {
        routes["GET /profile/games"] = json(storeCopies)
        routes["GET /profile/games?shop=launchbox"] = json("[]")
        routes["PUT /profile/games/steam/870780/unfavorite"] = empty()
        routes["PUT /profile/games/epic/calluna:item1/unfavorite"] = empty()
        routes["PUT /profile/games/steam/870780/collection"] = empty()
        routes["PUT /profile/games/epic/calluna:item1/collection"] = empty()
        routes["PUT /profile/games/steam/870780/playtime"] = empty()
        routes["DELETE /profile/games/steam/870780"] = empty()
        val library = NetworkLibraryRepository(api, SignedIn, scope, OkHttpClient(), offline, network)
        eventually { library.games.first { it.isNotEmpty() } }

        // Asked from the Epic copy's id, the edit still covers the whole card.
        assertTrue(eventually { library.toggleFavorite("epic:calluna:item1") })
        assertFalse(library.games.value.first().isFavorite)
        assertEquals(1, sent("PUT", "/profile/games/steam/870780/unfavorite").size)
        assertEquals(1, sent("PUT", "/profile/games/epic/calluna:item1/unfavorite").size)

        assertTrue(eventually { library.setCollections("steam:870780", setOf("Col00003")) })
        assertEquals(setOf("Col00003"), library.games.value.first().collectionIds)
        assertEquals(2, (sent("PUT", "/profile/games/steam/870780/collection") + sent("PUT", "/profile/games/epic/calluna:item1/collection")).size)

        assertTrue(eventually { library.updatePlaytime("steam:870780", hydraMinutes = 60) })
        assertEquals(1, requests.count { it.method == "PUT" && it.url.encodedPath.endsWith("/playtime") })
        // Store time stays on top of the new Hydra hour.
        assertEquals(60 + 840 + 470, library.games.value.first().playtimeMinutes)

        // One copy refuses removal: the card stays.
        assertFalse(eventually { library.removeFromLibrary("steam:870780") })
        assertTrue(library.games.value.any { it.game.id == "steam:870780" })
        assertEquals(1, sent("DELETE", "/profile/games/epic/calluna:item1").size)
    }

    @Test
    fun artworkComesFromSteamGridDbAndCanBeReset() {
        routes["GET /profile/games"] = json("""[{"objectId":"1","shop":"steam","title":"One","coverImageUrl":"https://img/store.png"}]""")
        routes["GET /profile/games?shop=launchbox"] = json("[]")
        routes["GET /games/steam/1/artwork/grids"] =
            json("""{"success":true,"data":[{"id":42,"url":"https://sgdb/42.png","thumb":"https://sgdb/42_thumb.png"}]}""")
        routes["PUT /profile/games/steam/1/artwork/grids"] = empty()
        routes["DELETE /profile/games/steam/1/artwork/grids"] = empty()
        val library = NetworkLibraryRepository(api, SignedIn, scope, OkHttpClient(), offline, network)
        eventually { library.games.first { it.isNotEmpty() } }

        val options = eventually { library.artworkOptions("steam:1", ArtworkKind.Cover) }.orEmpty()

        assertEquals(listOf("https://sgdb/42_thumb.png"), options.map { it.thumbnailUrl })
        val query = sent("GET", "/games/steam/1/artwork/grids").single().url
        assertEquals("false", query.queryParameter("nsfw"))
        assertEquals("600x900,342x482,660x930", query.queryParameter("dimensions"))
        // No logos on SteamGridDB answers 404, which just means no options.
        assertEquals(emptyList<ArtworkOption>(), eventually { library.artworkOptions("steam:1", ArtworkKind.Logo) })

        assertTrue(eventually { library.setArtwork("steam:1", ArtworkKind.Cover, options.single()) })
        assertEquals(
            """{"source":"steamgriddb","url":"https://sgdb/42.png"}""",
            sent("PUT", "/profile/games/steam/1/artwork/grids").single().body?.utf8(),
        )
        assertEquals("https://sgdb/42.png", library.games.value.single().game.coverUrl)

        assertTrue(eventually { library.resetArtwork("steam:1", ArtworkKind.Cover) })
        assertEquals("https://img/store.png", library.games.value.single().game.coverUrl)
    }

    @Test
    fun anAnsweredRequestReloadsFriendsToo() {
        routes["GET /profile/friends"] = json("""{"totalFriends":1,"friends":[{"id":"Fr000001","displayName":"Ana","isOnline":true}]}""")
        routes["GET /profile/friend-requests"] = json("""[{"id":"Us000004","displayName":"Duda","type":"SENT"}]""")
        val signals = FriendSignals()
        val friends = NetworkFriendsRepository(api, SignedIn, scope, offline, network, signals)
        eventually { friends.friends.first { it.size == 1 } }
        eventually { friends.requests.first { it.size == 1 } }

        routes["GET /profile/friends"] = json(
            """{"totalFriends":2,"friends":[
                {"id":"Fr000001","displayName":"Ana","isOnline":true},
                {"id":"Us000004","displayName":"Duda","isOnline":true}]}""",
        )
        routes["GET /profile/friend-requests"] = json("[]")
        signals.emit(FriendSignal.Requests)

        val list = eventually { friends.friends.first { it.size == 2 } }
        assertEquals(listOf("Fr000001", "Us000004"), list.map { it.user.id })
        eventually { friends.requests.first { it.isEmpty() } }
    }

    @Test
    fun signedOutEditsNeverReachTheApi() {
        val signedOut = TestSession(signedIn = false)
        val library = NetworkLibraryRepository(api, signedOut, scope, OkHttpClient(), offline, network)
        val friends = NetworkFriendsRepository(api, signedOut, scope, offline, network)

        eventually {
            assertEquals(CollectionResult.Failed, library.createCollection("Soulslikes"))
            assertFalse(library.deleteCollection("Col00001"))
            friends.sendRequest("Fr000001")
            friends.acceptRequest("Us000003")
            friends.refuseRequest("Us000003")
            friends.cancelRequest("Us000004")
            friends.undoFriendship("Fr000001")
            friends.blockUser("Fr000001")
        }

        assertTrue(requests.isEmpty())
    }

    @Test
    fun friendsAndRequestsComeFromTheAccount() {
        routes["GET /profile/friends"] = json(
            """{"totalFriends":2,"friends":[
                {"id":"Fr000001","displayName":"Ana","isOnline":true,
                 "backgroundImageUrl":"https://cdn.example/ana-banner.jpg",
                 "currentGame":{"objectId":"1030300","shop":"steam","title":"Silksong","sessionDurationInSeconds":600}},
                {"id":"Fr000002","displayName":"Bia","isOnline":false}]}""",
        )
        routes["GET /profile/friend-requests"] = json(
            """[{"id":"Us000003","displayName":"Caio","type":"RECEIVED","createdAt":"2026-09-01T10:00:00.000Z"},
                {"id":"Us000004","displayName":"Duda","type":"SENT"}]""",
        )
        routes["PATCH /profile/friend-requests/Us000003"] = empty()
        val friends = NetworkFriendsRepository(api, SignedIn, scope, offline, network)

        val list = eventually { friends.friends.first { it.isNotEmpty() } }
        assertEquals(listOf(Presence.InGame, Presence.Offline), list.map { it.presence })
        assertEquals("steam:1030300", list.first().currentGame?.game?.id)
        assertEquals(listOf("https://cdn.example/ana-banner.jpg", null), list.map { it.bannerUrl })
        assertEquals(listOf(true, false), list.map { it.user.isCloudSubscriber })
        val pending = eventually { friends.requests.first { it.isNotEmpty() } }
        assertEquals(listOf(FriendRequest.Direction.Received, FriendRequest.Direction.Sent), pending.map { it.direction })

        eventually { friends.acceptRequest("Us000003") }
        assertEquals("""{"requestState":"ACCEPTED"}""", sent("PATCH", "/profile/friend-requests/Us000003").single().body?.utf8())
    }

    @Test
    fun ownProfileUsesTheAccountAndOthersFollowYourFriendLists() {
        routes["GET /profile/me"] = json(me)
        routes["GET /users/Me000001"] = json("""{"id":"Me000001","displayName":"Night Owl","profileVisibility":"FRIENDS"}""")
        routes["GET /users/Fr000009"] = json("""{"id":"Fr000009","displayName":"Eva","profileVisibility":"FRIENDS"}""")
        val account = AccountRepository(api, SignedIn, offline, network, scope)
        val friends = FixedFriends()
        val profiles = NetworkProfileRepository(api, account, friends, SignedIn, offline, OkHttpClient())

        val own = eventually { profiles.profile("me").first() }
        assertEquals(Relation.Self, own.relation)
        assertEquals("Me000001", own.friendCode)
        assertTrue(own.user.isCloudSubscriber)
        assertFalse(own.isPrivate)

        val other = eventually { profiles.profile("Fr000009").first() }
        // Friends-only and not friends: hidden, and you can send a request.
        assertTrue(other.isPrivate)
        assertEquals(Relation.None, other.relation)

        val light = eventually { profiles.me.first { it.user.id == "Me000001" } }
        assertEquals("Night Owl", light.user.displayName)
    }

    @Test
    fun profileLibraryPagesFilterAndSouvenirActionsUseTheOwnersPaths() {
        val pinned = """{"objectId":"5","shop":"steam","title":"Pinned","isPinned":true,"achievementCount":10,"unlockedAchievementCount":10}"""
        val page = listOf("1", "2", "3", "4", "6").joinToString(",") { game(it) }
        routes["GET /users/Fr000009/library"] = json("""{"library":[$page],"pinnedGames":[$pinned],"totalCount":7}""")
        routes["POST /users/Fr000009/souvenirs/Sv000001/like"] = empty()
        routes["POST /users/Fr000009/report"] = empty()
        val account = AccountRepository(api, SignedIn, offline, network, scope)
        val profiles = NetworkProfileRepository(api, account, FixedFriends(), SignedIn, offline, OkHttpClient())

        val library = eventually {
            profiles.libraryPage("Fr000009", ProfileLibrarySort.Playtime, ProfileLibraryPlatform.Pc, skip = 0, take = 5)
        }

        assertEquals(listOf("steam:1", "steam:2", "steam:3", "steam:4", "steam:6"), library.games.map { it.game.id })
        assertTrue(library.pinned.single().isPinned)
        assertEquals(7, library.total)
        assertEquals(5, library.nextSkip)
        val url = sent("GET", "/users/Fr000009/library").single().url
        assertEquals("playtime", url.queryParameter("sortBy"))
        // PC is Steam and Epic games, as the desktop asks for them.
        assertEquals(listOf("steam", "epic"), url.queryParameterValues("shop"))

        assertTrue(eventually { profiles.toggleSouvenirLike("Fr000009", "Sv000001") })
        // Refused likes report back, so the screen can undo its optimistic heart.
        assertFalse(eventually { profiles.toggleSouvenirLike("Fr000009", "Sv000404") })
        assertTrue(eventually { profiles.reportUser("Fr000009", ReportReason.SexualContent, "  spam links ") })
        assertEquals(
            """{"reason":"sexual_content","description":"spam links"}""",
            sent("POST", "/users/Fr000009/report").single().body?.utf8(),
        )
    }

    @Test
    fun profileGamesKnowTheirCustomCovers() {
        val custom = """{"objectId":"77","shop":"launchbox","title":"Patapon","customLibraryImageUrl":"https://img/custom.png","coverImageUrl":"https://img/cover.png"}"""
        val plain = """{"objectId":"78","shop":"launchbox","title":"LocoRoco","coverImageUrl":"https://img/cover.png"}"""
        routes["GET /users/Fr000009/library"] = json("""{"library":[$custom,$plain],"pinnedGames":[$custom],"totalCount":2}""")
        val account = AccountRepository(api, SignedIn, offline, network, scope)
        val profiles = NetworkProfileRepository(api, account, FixedFriends(), SignedIn, offline, OkHttpClient())

        val library = eventually {
            profiles.libraryPage("Fr000009", ProfileLibrarySort.Playtime, ProfileLibraryPlatform.Classics, skip = 0, take = 5)
        }

        assertEquals(listOf("https://img/custom.png", null), library.games.map { it.customArtwork.cover })
        assertEquals(listOf("https://img/custom.png", "https://img/cover.png"), library.games.map { it.game.coverUrl })
        assertEquals("https://img/custom.png", library.pinned.single().customArtwork.cover)
    }

    /** An API on a port nobody listens on: every call fails like it does offline. */
    private val unreachableApi by lazy {
        val gone = MockWebServer().apply { start() }
        val url = gone.url("/").toString()
        gone.close()
        createHydraApi(OkHttpClient(), url)
    }

    @Test
    fun onlyAFreshAnswerConfirmsTheMembership() {
        routes["GET /profile/me"] = json(me)
        val online = AccountRepository(api, SignedIn, offline, network, scope)
        assertEquals(true, eventually { online.confirmedMembership.first { it != null } })

        val saved = AccountRepository(unreachableApi, SignedIn, offline, TestNetwork(online = false), scope)
        eventually { saved.me.first { it != null } }
        assertNull(saved.confirmedMembership.value)
    }

    @Test
    fun aFreeAccountIsConfirmedAsNotAMember() {
        routes["GET /profile/me"] = json("""{"id":"Me000001","displayName":"Night Owl"}""")
        val account = AccountRepository(api, SignedIn, offline, network, scope)
        assertEquals(false, eventually { account.confirmedMembership.first { it != null } })
    }

    @Test
    fun signingOutForgetsTheConfirmedMembership() {
        routes["GET /profile/me"] = json(me)
        val signedIn = MutableStateFlow(true)
        val session = object : SessionRepository by SignedIn {
            override val signedIn = signedIn
        }
        val account = AccountRepository(api, session, offline, network, scope)
        eventually { account.confirmedMembership.first { it != null } }

        signedIn.value = false

        assertNull(eventually { account.confirmedMembership.first { it == null } })
    }

    @Test
    fun offlineTheAccountLibraryAndFriendsShowTheLastCopy() {
        routes["GET /profile/me"] = json(me)
        routes["GET /profile/games"] = json("[${game("1", favorite = true)}]")
        routes["GET /profile/games?shop=launchbox"] = json("[]")
        routes["GET /profile/games/collections"] = json("""[{"id":"Col00001","name":"Soulslikes","gamesCount":1}]""")
        routes["GET /profile/friends"] = json(
            """{"totalFriends":1,"friends":[{"id":"Fr000001","displayName":"Ana","isOnline":true,
                "currentGame":{"objectId":"1030300","shop":"steam","title":"Silksong","sessionDurationInSeconds":600}}]}""",
        )
        routes["GET /profile/friend-requests"] = json("""[{"id":"Us000003","displayName":"Caio","type":"RECEIVED"}]""")
        val onlineAccount = AccountRepository(api, SignedIn, offline, network, scope)
        val onlineLibrary = NetworkLibraryRepository(api, SignedIn, scope, OkHttpClient(), offline, network)
        val onlineFriends = NetworkFriendsRepository(api, SignedIn, scope, offline, network)
        eventually {
            onlineAccount.me.first { it != null }
            onlineLibrary.collections.first { it.isNotEmpty() }
            onlineFriends.friends.first { it.isNotEmpty() }
            onlineFriends.requests.first { it.isNotEmpty() }
        }

        // The app opens again with no connection.
        val offlineNetwork = TestNetwork(online = false)
        val account = AccountRepository(unreachableApi, SignedIn, offline, offlineNetwork, scope)
        val library = NetworkLibraryRepository(unreachableApi, SignedIn, scope, OkHttpClient(), offline, offlineNetwork)
        val friends = NetworkFriendsRepository(unreachableApi, SignedIn, scope, offline, offlineNetwork)

        assertEquals("Night Owl", eventually { account.me.first { it != null } }?.displayName)
        val games = eventually { library.games.first { it.isNotEmpty() } }
        assertEquals(listOf("steam:1"), games.map { it.game.id })
        assertTrue(games.single().isFavorite)
        assertEquals(listOf("Soulslikes"), eventually { library.collections.first { it.isNotEmpty() } }.map { it.name })
        assertFalse(eventually { library.sync() })
        // Whether a friend is online or playing was true when saved, not now.
        val ana = eventually { friends.friends.first { it.isNotEmpty() } }.single()
        assertEquals(Presence.Unknown, ana.presence)
        assertNull(ana.currentGame)
        assertEquals(listOf("Caio"), eventually { friends.requests.first { it.isNotEmpty() } }.map { it.user.displayName })
    }

    @Test
    fun aSavedEditReachesTheOfflineCopy() {
        routes["GET /profile/games"] = json("[${game("1")}]")
        routes["GET /profile/games?shop=launchbox"] = json("[]")
        routes["PUT /profile/games/steam/1/favorite"] = empty()
        val library = NetworkLibraryRepository(api, SignedIn, scope, OkHttpClient(), offline, network)
            .apply { resyncDelayMillis = 0 }
        eventually { library.games.first { it.isNotEmpty() } }

        // The API now has it favourited; the reload after the edit saves that.
        routes["GET /profile/games"] = json("[${game("1", favorite = true)}]")
        assertTrue(eventually { library.toggleFavorite("steam:1") })
        val saved = eventually {
            var copy: List<LibraryGameDto>? = null
            while (copy?.single()?.isFavorite != true) {
                delay(50)
                copy = offline.read(OfflineStore.Shelf.Account, "library/games", ListSerializer(LibraryGameDto.serializer()))
            }
            copy
        }
        assertEquals("1", saved.single().objectId)
    }

    @Test
    fun reviewTextIsPostedAsEscapedParagraphs() {
        assertEquals("<p>Great &lt;3 &amp; more</p><p>Second line</p>", reviewHtml("  Great <3 & more\nSecond line \n"))
    }

    @Test
    fun visibilityMapsBothWays() {
        ProfileVisibility.entries.forEach { assertEquals(it, visibilityOf(it.apiValue)) }
        assertEquals(ProfileVisibility.Public, visibilityOf(null))
    }
}
