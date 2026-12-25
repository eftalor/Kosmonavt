import Foundation

/// Every checks file adds its function here.
func runAllChecks() {
    layoutTreeChecks()
    screenOrderChecks()
    screenDirectionChecks()
    actionChecks()
    reviewFixChecks()
    dropZoneChecks()
    configChecks()
    filePanelChecks()
    zoomChecks()
    noRoomChecks()
    narrowSplitChecks()
    sliverChecks()
    largestTileFallbackChecks()
    twoEdgeResizeChecks()
    centredChecks()
    floatBorderChecks()
    makeRoomChecks()
    tabChecks()
    mousePressChecks()
    resizeOrMoveChecks()
    layoutTreeFuzzChecks()
}
