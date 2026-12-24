import XCTest

/// Profiles on the fakes: yours (`-HydraRoute myProfile`, on the Settings tab) and Ana's, a friend
/// (`-HydraRoute profile`, on the Friends tab).
final class ProfileUITests: HydraUITestCase {
    /// The profile's Library / Reviews / Gallery tab whose title starts with `title` ("Gallery 2").
    @MainActor
    private func profileTab(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        Flow.labelled(app.descendants(matching: .any)["profile.tabs"].buttons, beginsWith: title)
    }

    @MainActor
    private func selected(_ app: XCUIApplication, _ title: String) -> Bool {
        Flow.until(5) { profileTab(app, title).isSelected }
    }

    /// A quick sideways drag across the middle of the screen, clear of the edges.
    @MainActor
    private func swipeContent(_ app: XCUIApplication, towardsNext: Bool, y: CGFloat = 0.45) {
        let (from, to): (CGFloat, CGFloat) = towardsNext ? (0.85, 0.05) : (0.15, 0.95)
        Flow.drag(app, from: CGVector(dx: from, dy: y), to: CGVector(dx: to, dy: y), hold: 0.01)
    }

    @MainActor
    func testPullingDownYourProfileRefreshesItAndKeepsItOpen() {
        let app = launch(open: "profile.refreshing")
        app.buttons["Your profile"].waitOrFail(timeout, "Home has no avatar").tap()
        app.buttons["Edit profile"].waitOrFail(timeout, "Your profile didn't open")
        Flow.waitForThePageToSettle()
        let refreshedBio = app.staticTexts["Refreshed just now."]
        XCTAssertFalse(refreshedBio.exists, "The profile refreshed before the pull")

        Flow.pullDown(app)
        XCTAssertTrue(refreshedBio.waitForExistence(timeout: timeout), "Pulling down didn't refresh your profile")
        XCTAssertTrue(app.navigationBars["Player One"].exists, "Pulling down closed your profile")
        snapshot(app, "profile-refreshed")
    }

    @MainActor
    func testPullingDownAFriendsProfileKeepsItOpen() {
        let app = launch(route: "tab.friends")
        Flow.labelled(app.buttons, beginsWith: "Marina").waitOrFail(timeout, "Friends has no Marina").tap()
        app.navigationBars["Marina"].waitOrFail(timeout, "Marina's profile didn't open")
        Flow.waitForThePageToSettle()

        Flow.pullDown(app)
        Flow.waitForThePageToSettle()
        XCTAssertTrue(app.navigationBars["Marina"].exists, "Pulling down closed Marina's profile")
        snapshot(app, "profile-friend-pulled")

        app.swipeBackFromEdge()
        XCTAssertTrue(app.navigationBars["Friends"].waitForExistence(timeout: timeout), "The edge swipe didn't go back to Friends")
    }

    @MainActor
    private func swipeBack(_ app: XCUIApplication, below button: XCUIElement) {
        let insideTheLeftEdge: CGFloat = 10
        let clearOfTheButton: CGFloat = 200
        let mostOfTheWidth: CGFloat = 330
        let shortestPress: TimeInterval = 0.05
        let start = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: insideTheLeftEdge, dy: button.frame.midY + clearOfTheButton))
        start.press(
            forDuration: shortestPress,
            thenDragTo: start.withOffset(CGVector(dx: mostOfTheWidth, dy: 0)),
            withVelocity: .slow, thenHoldForDuration: 0
        )
    }

    @MainActor
    private func badgeBackButton(_ app: XCUIApplication) -> XCUIElement? {
        app.buttons.matching(identifier: "BackButton").allElementsBoundByIndex.first { $0.isHittable }
    }

    @MainActor
    func testBadgesSheetStaysOnScreenBetweenTheListAndABadge() {
        let app = launch(route: "myProfile", open: "profile.badges")
        let badges = app.buttons.matching(Flow.predicate("label CONTAINS %@", "Awarded for being part of Hydra"))
        badges.firstMatch.waitOrFail(timeout, "The badges never showed")
        Flow.waitForThePageToSettle()
        let rightEdgeOfTheSheet = CGRect(x: 0.95, y: 0.7, width: 0.02, height: 0.15)
        let dimmestShareOfTheSheet = 0.8
        let fewestScreenshots = 30
        let sheetAtRest = Flow.brightness(XCUIScreen.main.screenshot(), in: rightEdgeOfTheSheet)
        var backButtonHeights: Set<CGFloat> = []
        var darkest = Double.infinity
        var watched = 0
        let badgesToOpen = 3
        let badgeClosedWithASwipe = 1
        for index in 0..<badgesToOpen {
            let shots = Flow.screenshots {
                badges.element(boundBy: index).tap()
                Flow.waitForThePageToSettle()
            }
            guard let back = badgeBackButton(app) else { return XCTFail("Badge \(index) didn't open") }
            backButtonHeights.insert(back.frame.minY.rounded())
            let closing = Flow.screenshots {
                if index == badgeClosedWithASwipe { swipeBack(app, below: back) } else { back.tap() }
                Flow.waitForThePageToSettle()
            }
            XCTAssertTrue(badges.element(boundBy: index).waitUntilHittable(timeout), "Back didn't return to the badges")
            watched += shots.count + closing.count
            darkest = min(darkest, (shots + closing).map { Flow.brightness($0, in: rightEdgeOfTheSheet) }.min() ?? 0)
        }
        XCTAssertGreaterThan(watched, fewestScreenshots, "Too few screenshots to see a flash")
        XCTAssertGreaterThan(darkest, sheetAtRest * dimmestShareOfTheSheet, "The sheet left the screen between the list and a badge")
        XCTAssertEqual(backButtonHeights.count, 1, "Badges opened at different heights: \(backButtonHeights)")
    }

    @MainActor
    func testSwipeLeftOverTheLibraryMovesToReviews() {
        // `profile.library` scrolls the tabs up under the bar, so the games fill the screen.
        let app = launch(route: "myProfile", open: "profile.library")
        profileTab(app, "Library").waitOrFail(timeout, "No profile tabs")
        app.otherElements["Hades, 15 hours played, 12 of 49 achievements"].waitOrFail(timeout, "The Library tab's games never showed")
        Flow.pause(1.5)
        XCTAssertTrue(profileTab(app, "Library").isSelected)

        swipeContent(app, towardsNext: true)
        XCTAssertTrue(selected(app, "Reviews"), "Swiping left over Library's games didn't move to Reviews")
        XCTAssertTrue(app.navigationBars["Player One"].exists, "The swipe opened something instead")
        XCTAssertTrue(app.staticTexts["No reviews yet"].waitForExistence(timeout: timeout), "Reviews isn't showing")
        snapshot(app, "profile-swiped-reviews")
    }

    @MainActor
    func testSwipeRightOverAReviewCardGoesBackToLibrary() {
        continueAfterFailure = true
        // Ana: no games, one review, one souvenir. `profile.reviews` opens on Reviews with the tabs
        // under the bar, so her review card sits right under them.
        let app = launch(route: "profile", open: "profile.reviews")
        let body = app.staticTexts["Best open world I have ever played."]
        body.waitOrFail(timeout, "Ana's review never showed")
        XCTAssertTrue(selected(app, "Reviews"), "The profile didn't open on Reviews")
        Flow.pause(1.5)
        snapshot(app, "profile-review-card")
        let y = body.frame.midY / app.windows.firstMatch.frame.height

        // Android's swipe sits on the whole LazyColumn and consumes the drag (`Modifier.tabSwipe`),
        // so it switches tabs over a card and never clicks it.
        swipeContent(app, towardsNext: false, y: y)
        XCTAssertTrue(selected(app, "Library"), "Swiping right over the review didn't go back to Library")
        XCTAssertTrue(app.navigationBars["Ana"].exists, "The swipe left the profile instead of switching tabs")
        snapshot(app, "profile-review-swiped-right")
    }

    @MainActor
    func testSwipeRightOnTheFirstTabGoesBack() {
        // On Library there's no previous tab, so a right swipe is iOS's full-width back swipe.
        let app = launch(route: "profile", open: "profile.library")
        profileTab(app, "Library").waitOrFail(timeout, "No profile tabs")
        XCTAssertTrue(app.staticTexts["Hmmm… nothing here"].waitForExistence(timeout: timeout), "Ana's library isn't the empty state")
        Flow.pause(1.5)
        swipeContent(app, towardsNext: false, y: 0.6)
        snapshot(app, "profile-first-tab-swiped-back")
        // The tab swipe leaves the drag to iOS: nothing switches.
        XCTAssertFalse(profileTab(app, "Reviews").exists && profileTab(app, "Reviews").isSelected, "A right swipe on the first tab switched tabs")
        XCTAssertTrue(app.navigationBars["Friends"].waitForExistence(timeout: timeout), "Swiping right on the first tab didn't go back")
    }

    @MainActor
    func testEdgeSwipeGoesBackFromALaterTab() {
        // The edge back swipe wins over the tab swipe on every tab.
        let app = launch(route: "profile", open: "profile.reviews")
        app.staticTexts["Best open world I have ever played."].waitOrFail(timeout, "Ana's review never showed")
        XCTAssertTrue(selected(app, "Reviews"), "The profile didn't open on Reviews")
        Flow.pause(1.5)
        Flow.drag(app, from: CGVector(dx: 0.003, dy: 0.6), to: CGVector(dx: 0.9, dy: 0.6), hold: 0.01)
        snapshot(app, "profile-edge-swiped-back")
        XCTAssertFalse(profileTab(app, "Library").exists && profileTab(app, "Library").isSelected, "The edge swipe switched to Library instead of being left to iOS")
        XCTAssertTrue(app.navigationBars["Friends"].waitForExistence(timeout: timeout), "The edge swipe on Reviews didn't go back")
    }

    @MainActor
    func testSwipeOverTheBlankUnderAShortTab() {
        // Ana's library is empty: "Hmmm… nothing here", then blank space down to the tab bar.
        let app = launch(route: "profile", open: "profile.library")
        profileTab(app, "Library").waitOrFail(timeout, "No profile tabs")
        XCTAssertTrue(app.staticTexts["Hmmm… nothing here"].waitForExistence(timeout: timeout), "Ana's library isn't the empty state")
        Flow.pause(1.5)
        swipeContent(app, towardsNext: true, y: 0.75)
        snapshot(app, "profile-swipe-blank")
        // Android puts the swipe on the whole LazyColumn (`Modifier.tabSwipe`); here it covers the
        // tab row down, the filler under a short tab included.
        XCTAssertTrue(selected(app, "Reviews"), "Swiping left over the blank under an empty Library didn't move to Reviews")
    }

    @MainActor
    func testOverflowMenuBlockAsksFirst() {
        let app = launch(route: "profile")
        let more = app.scrollViews.buttons["More options"].firstMatch
        more.waitOrFail(timeout, "No More options on a friend's profile")
        more.tap()
        for item in ["Share profile", "Copy friend code", "Report profile", "Undo friendship", "Block user"] {
            XCTAssertNotNil(Flow.hittable(app.buttons.matching(Flow.predicate("label BEGINSWITH %@", item)), timeout: 3), "The menu has no \(item)")
        }
        snapshot(app, "profile-menu")
        Flow.tapButton(app, "Block user")

        XCTAssertTrue(app.staticTexts["Block Ana?"].waitForExistence(timeout: timeout), "No block confirmation")
        XCTAssertTrue(app.staticTexts["This will block Ana"].exists, "The confirmation lost its message")
        snapshot(app, "profile-block-confirm")
        Flow.tapButton(app, "Block user")
        XCTAssertTrue(app.staticTexts["User blocked successfully"].waitForExistence(timeout: timeout), "No toast after blocking")
    }

    @MainActor
    func testEditSheetSettingsLinkSwitchesToSettings() {
        // From Home, so the link has another tab to switch to.
        let app = launch()
        app.buttons["Your profile"].waitOrFail(timeout).tap()
        let edit = app.buttons["Edit profile"]
        edit.waitOrFail(timeout, "Your profile has no Edit profile")
        edit.tap()
        XCTAssertTrue(app.staticTexts["Edit profile"].waitForExistence(timeout: timeout), "The edit sheet didn't open")
        XCTAssertTrue(app.textFields["Display name"].exists || app.textFields.firstMatch.exists, "The edit sheet has no name field")
        snapshot(app, "profile-edit-sheet")

        // The privacy hint is one button, so VoiceOver can reach it.
        let link = app.buttons["profile.edit.settingsLink"]
        XCTAssertTrue(link.waitForExistence(timeout: timeout), "No Settings link in the edit sheet's privacy hint")
        XCTAssertTrue(link.label.hasPrefix("Who can see your profile is set in"), "The link lost its words: \(link.label)")
        XCTAssertTrue(link.frame.width > 0 && link.frame.height > 0, "The link has no frame: \(link.frame)")
        XCTAssertTrue(link.isHittable, "The Settings link isn't hittable")
        link.tap()
        XCTAssertTrue(Flow.until { app.tab("Settings").isSelected }, "The Settings link didn't switch to the Settings tab")
        XCTAssertFalse(app.staticTexts["Edit profile"].exists, "The edit sheet stayed open")
        XCTAssertTrue(app.buttons["Privacy"].waitForExistence(timeout: timeout), "The Settings list isn't showing")
        snapshot(app, "profile-edit-settings-link")
    }

    @MainActor
    func testOwnFriendsViewAllSwitchesToFriends() {
        let app = launch(route: "myProfile", open: "profile.friends")
        let viewAll = app.buttons["View all"]
        viewAll.waitOrFail(timeout, "No View all on your own friends row")
        Flow.scrollTo(viewAll, in: app.scrollViews.firstMatch)
        snapshot(app, "profile-friends-row")
        viewAll.tap()
        XCTAssertTrue(Flow.until { app.tab("Friends").isSelected }, "View all didn't switch to the Friends tab")
        XCTAssertTrue(app.navigationBars["Friends"].waitForExistence(timeout: timeout), "The Friends screen isn't showing")
        snapshot(app, "profile-view-all-friends")
    }

    @MainActor
    func testLongPressGameOpensItsActions() {
        let app = launch(route: "myProfile", open: "profile.library")
        let witcher = app.otherElements["The Witcher 3: Wild Hunt, 90 hours played, 40 of 78 achievements"]
        witcher.waitOrFail(timeout, "The Library tab's games never showed")
        Flow.pause(1)
        witcher.press(forDuration: 1)
        XCTAssertTrue(app.buttons["Game details"].waitForExistence(timeout: timeout), "Long-pressing a game didn't open its actions")
        XCTAssertTrue(app.buttons["Pin to profile"].exists || app.buttons["Unpin from profile"].exists, "No pin action")
        let wasFavorite = app.buttons["Remove from favorites"].exists
        XCTAssertTrue(wasFavorite || app.buttons["Add to favorites"].exists, "No favourite action")
        snapshot(app, "profile-game-actions")

        // The favourite action closes the sheet and flips, as a second long press shows.
        app.buttons[wasFavorite ? "Remove from favorites" : "Add to favorites"].tap()
        XCTAssertTrue(Flow.until { !app.buttons["Game details"].exists }, "The actions sheet stayed open")
        Flow.pause(0.5)
        witcher.press(forDuration: 1)
        XCTAssertTrue(
            app.buttons[wasFavorite ? "Add to favorites" : "Remove from favorites"].waitForExistence(timeout: timeout),
            "The favourite action didn't change the game"
        )
    }

    @MainActor
    func testGalleryViewerSwipesBetweenPictures() {
        let app = launch(route: "myProfile", open: "profile.gallery")
        let tile = app.buttons["The Witcher 3: Wild Hunt"].firstMatch
        tile.waitOrFail(timeout, "The gallery's first tile never showed")
        Flow.pause(1.5)
        tile.tap()
        let counter = Flow.labelled(app.staticTexts, beginsWith: "1 of ")
        counter.waitOrFail(timeout, "The viewer never opened on the first picture")
        let total = String(counter.label.dropFirst("1 of ".count))
        Flow.pause(1)

        swipeContent(app, towardsNext: true, y: 0.5)
        XCTAssertTrue(app.staticTexts["2 of \(total)"].waitForExistence(timeout: timeout), "Swiping left in the viewer didn't page to the second picture")
        snapshot(app, "profile-viewer-swiped-next")

        swipeContent(app, towardsNext: false, y: 0.5)
        XCTAssertTrue(app.staticTexts["1 of \(total)"].waitForExistence(timeout: timeout), "Swiping right didn't page back to the first picture")

        swipeContent(app, towardsNext: false, y: 0.5)
        Flow.pause(1)
        XCTAssertTrue(app.staticTexts["1 of \(total)"].exists, "Swiping right on the first picture left it")
        XCTAssertTrue(app.buttons["Close"].exists, "Swiping right on the first picture closed the viewer")
    }
}
