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
    floatBorderChecks()
    makeRoomChecks()
    layoutTreeFuzzChecks()
}
