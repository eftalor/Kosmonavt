// Private calls that every macOS window manager relies on, declared in C so Swift calls them with the C calling
// convention (a Swift declaration by symbol name, @_silgen_name, uses Swift's, which isn't supported for C).
#pragma once
#include <ApplicationServices/ApplicationServices.h>

CF_ASSUME_NONNULL_BEGIN

/// The window server's number for an Accessibility window element.
AXError _AXUIElementGetWindow(AXUIElementRef element, CGWindowID *identifier);

typedef int CGSConnectionID;

CGSConnectionID CGSMainConnectionID(void);

/// Per display: its identifier, its Spaces and the current one.
CFArrayRef _Nullable CGSCopyManagedDisplaySpaces(CGSConnectionID cid) CF_RETURNS_RETAINED;

/// The Spaces the given windows (CFNumbers) are on, as one list.
CFArrayRef _Nullable CGSCopySpacesForWindows(CGSConnectionID cid, int mask, CFArrayRef windows) CF_RETURNS_RETAINED;

CF_ASSUME_NONNULL_END
