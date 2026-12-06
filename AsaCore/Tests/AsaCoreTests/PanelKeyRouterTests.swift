import Testing
@testable import AsaCore

/// 最終レビューの指摘 1: 日本語入力の変換中はキーを横取りしない
struct PanelKeyRouterTests {
    func ctx(marked: Bool = false, image: Bool = false, queryEmpty: Bool = true, previewing: Bool = false) -> PanelKeyContext {
        PanelKeyContext(hasMarkedText: marked, isImageTab: image, queryEmpty: queryEmpty, previewing: previewing)
    }

    @Test func passesEverythingThroughWhileComposing() {
        for code: UInt16 in [36, 76, 126, 125, 123, 124, 48, 49, 53, 51] {
            #expect(PanelKeyRouter.action(keyCode: code, command: false, characters: "", context: ctx(marked: true)) == nil)
        }
        #expect(PanelKeyRouter.action(keyCode: 35, command: true, characters: "p", context: ctx(marked: true)) == nil)
    }

    @Test func routesKeysWhenNotComposing() {
        #expect(PanelKeyRouter.action(keyCode: 36, command: false, characters: "", context: ctx()) == .pick)
        #expect(PanelKeyRouter.action(keyCode: 126, command: false, characters: "", context: ctx()) == .move(.up))
        #expect(PanelKeyRouter.action(keyCode: 53, command: false, characters: "", context: ctx()) == .close)
        #expect(PanelKeyRouter.action(keyCode: 53, command: false, characters: "", context: ctx(previewing: true)) == .closePreview)
        #expect(PanelKeyRouter.action(keyCode: 48, command: false, characters: "", context: ctx()) == .cycleTab)
        #expect(PanelKeyRouter.action(keyCode: 51, command: true, characters: "", context: ctx()) == .delete)
        #expect(PanelKeyRouter.action(keyCode: 35, command: true, characters: "p", context: ctx()) == .togglePin)
        #expect(PanelKeyRouter.action(keyCode: 20, command: true, characters: "3", context: ctx()) == .pickNumber(3))
    }

    @Test func arrowsLeftRightOnlyInImageTab() {
        #expect(PanelKeyRouter.action(keyCode: 123, command: false, characters: "", context: ctx()) == nil)
        #expect(PanelKeyRouter.action(keyCode: 124, command: false, characters: "", context: ctx(image: true)) == .move(.right))
    }

    @Test func spacePreviewsOnlyWithEmptyQuery() {
        #expect(PanelKeyRouter.action(keyCode: 49, command: false, characters: " ", context: ctx()) == .togglePreview)
        #expect(PanelKeyRouter.action(keyCode: 49, command: false, characters: " ", context: ctx(queryEmpty: false)) == nil)
        #expect(PanelKeyRouter.action(keyCode: 51, command: false, characters: "", context: ctx()) == nil)
    }
}
