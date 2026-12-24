/// A window behind a macOS tab. The window server still has it, but not on screen and on no Space, and its app doesn't
/// list it (seen with Finder). All three are needed: a new window can be on no Space for a moment too.
public enum HiddenTab {
    /// `onScreen`: nil when the window server doesn't have the window at all (closed, not hidden).
    public static func isHidden(onScreen: Bool?, spaces: [UInt64], listed: Bool) -> Bool {
        onScreen == false && spaces.isEmpty && !listed
    }
}
