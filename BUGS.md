# BUGS — רשימת עבודה

מקור: סקירת קוד של אביחי (סוקר Swift בכיר), 2026-12-20.
סדר העבודה: חמשת הראשונים (TOP5) קודם, תיקון אחד לכל commit, `swift run core-checks` ו-`scripts/b.sh` (אפס אזהרות) אחרי כל תיקון.
בלי שינוי התנהגות מעבר לתיקון עצמו. סימון: `[x]` + hash של ה-commit כשהפריט סגור.

## TOP5 (קודם כול)

1. ניסיון חוזר ל-watcher של אפליקציות שכבר רצות בהפעלה (פריט 1).
2. ביטול ו-generation ל-retile (פריט 2).
3. `LayoutTree.insert` מחזירה `Bool` + בדיקת אינווריאנט (פריט 4).
4. פחות קריאות IPC (פריטים 22, 25–29).
5. הוצאת ליבת `TilingState` ל-`KosmonavtCore` + fuzz (פריט 30).

## קריטי

- [x] `5a587e5` **1. אפליקציה שכבר רצה בהפעלה עלולה לא לקבל AX observer לעולם.**
  `AppWatcher.start()` מחזירה `tryStart() ?? []` (`WindowTracker.swift:54`), ו-`WindowTracker.start()` לא מנסה שוב (`:217`).
  ה-observer נשאר nil, `watch()` (`:111`) יוצאת מיד, ואף אירוע לא מגיע. המסלול של אפליקציה שהופעלה אחר כך (`begin`, `:256`) כן מנסה שוב, וההפעלה הראשונית לא.
  תיקון: כשנכשל, לקרוא ל-`begin(w, pid:, attempt: 0)`; למחוק את `start()` שבולעת את ה-nil.
- [x] `7993ae0` **2. ל-retile אין ביטול ואין generation** (`Manager.swift:644-681`).
  הבלוק ישן עד 0.6 שנ' לכל חלון שמסרב (`:662-666`), תור עבודה מצטבר מחיל מסגרות ישנות, ו-`refusedTiles` (`:686`) רץ אחרי שהעץ כבר השתנה. טיפול ה-AX רץ על אותו תור (`WindowTracker.swift:156`).
  תיקון: `CancelFlag` לכל `SpaceKey` (`Mutex`), מונה generation, שמירה על `refusedTiles`, וניסיונות חוזרים דרך `queue.asyncAfter` עם קריאה חוזרת של המסגרת במקום `usleep`.
- [x] `a47f33e` **3. `moveFocused` עושה `usleep` עד 3.8 שנ' על תור האפליקציה ביציאה ממסך מלא** (`Manager.swift:434-435`).

## בינוני

- [x] `3b5db94` **4. `LayoutTree.insert` נכשלת בשקט** (`LayoutTree.swift:36-37`) כש-frames הוא `[:]`, ו-`Manager.place` (`:257-259`) רושמת את החלון בכל זאת: חלון מנוהל שלא נמצא בעץ.
  אותו דבר ב-drag עם `.fill` (`DropZones.swift:56-58`, `DragController.swift:133`). retile עם frames ריק לא עושה כלום ולא כותב ללוג.
  תיקון: `insert` מחזירה `Bool`, `place` בודקת אותה וקוראת ל-`noteFloat`, ו-`assertInvariants` ב-DEBUG.
  _בוצע: `insert` ו-`apply` מחזירות `Bool` ולא משנות את העץ כשנכשלו. `place` מציפה את החלון ("no room on its screen"). drop שנכשל חוזר ל-tile, ו-`finishMove` מזיז את החלון כצף. retile בלי frames כותב ללוג. `assertInvariants` (DEBUG) רץ בתחילת כל retile. נוספו בדיקות ב-`noRoomChecks`._
- [x] `7665290` **5. דליפה ב-`floatNoted`** (`Manager.swift:131`). `appTerminated` (`:136-138`) לא מנקה את `originalFrame`/`userFloated`/`floatNoted`.
- [x] `fb9ea20` **6. `AppWatcher.handle` לא בודקת `stopped`** (`WindowTracker.swift:123`).
- [x] `d217322` **7. `spaceChanged` כש-`Screens.current()` ריק** (`Manager.swift:295-297`) מוחקת את כל העצים. להוסיף guard.
- [x] `50e0376` **8. החלפה בין מסכים שמה ב-`inFlight` רק מזהה אחד** (`DragController.swift:121-127,137`), כך ש-reconcile עלול לפנות את החלון השני.
- [x] `a9ba272` **9. `currentKey` מחזירה `space:0`** (`Manager.swift:174`), והעץ הזה אף פעם לא מוחל.

## נמוך

- [x] `75f05dc` **10. `update()`** (`:81`) לא מאפסת את `roomMade`/`selfMoved`.
- [x] `9c8389f` **11. הלוג מתגלגל רק בפתיחה** (`Log.swift:29-40`).
- [x] `fedf996` **12. ההמרה ממיקום הסמן לקואורדינטות AX משוכפלת ב-4 מקומות.**

## מקביליות (לא נמצאו data races אמיתיים)

- [ ] **13. `AppWatcher` מסומן `@unchecked Sendable`** (`WindowTracker.swift:34`). להפוך ל-actor עם executor של `DispatchSerialQueue`.
  _דולג: refactor בלי תיקון התנהגות. כל הקריאות ל-`queue.async` עוברות ל-`await`, וה-callback של AX (C, על ה-run loop הראשי) צריך גשר. יש פה החלטות עיצוב, וטעות תופיע רק כשהאפליקציה רצה._
- [x] `7a71ba3` **14. `Collected`/`Lines` עם `NSLock`**: להעביר ל-`Mutex`/`OSAllocatedUnfairLock`.
- [ ] **15. `main.async` + `assumeIsolated` בערך 20 פעם**: helper בשם `onMain`.
  _דולג: refactor מכני בלי תיקון. ההעדפה כרגע היא לתיקוני נכונות, ושינוי בכ-20 מקומות מגדיל את ה-diff של 0.8.1 בלי תועלת למשתמש._
- [x] `8d075e2` **16. `Debug.swift:25-28`**: משתנה שנלכד ב-closure `@Sendable`. להשתמש ב-`Once`.
- [ ] **17. swift-tools 6.0, language mode v6.**
  _דולג: ב-language mode 6 מתווספות בדיקות בידוד בזמן ריצה (closure מסומן `@MainActor` שנקרא מחוץ ל-main קורס). callbacks של AX, NotificationCenter ו-CGS מגיעים מכמה threads, ו-build לא יכול לבדוק את זה. צריך מעבר עם האפליקציה רצה._
- [x] `66d1cd5` **18. לתעד למה `AXWindow` בטוח כ-`Sendable`.**

## AppKit / AX

- [x] `1de9d58` **19. `@_silgen_name`** (`Private.swift:8-15`) הוא calling convention לא נתמך. להעביר ל-target של C.
- [x] `638e892` **20. `CFRunLoopAddSource` עם `.defaultMode`** (`WindowTracker.swift:70`): להחליף ב-`.commonModes`.
- [x] `e5aff8c` **21. `AXWindow.attr`** (`AXWindow.swift:72-76`): לבדוק `CFGetTypeID`.
- [~] **22. `WindowInfo.init`** (`WindowTracker.swift:13-17`): 7–8 קריאות IPC לכל חלון. להשתמש ב-`AXUIElementCopyMultipleAttributeValues` ולקצר לפי subrole.
  _חלקי: הקיצור לפי subrole בוצע ב-`7d1cc24`. חלון שאינו standard חוסך 3 קריאות, ו-`fullScreen` עדיין נקרא כי `moveFocused` צריך אותו._
  _דולג: האיחוד ל-`AXUIElementCopyMultipleAttributeValues`. הפענוח תלוי במה שכל אפליקציה מחזירה (placeholder של `kAXValueAXErrorType` לתכונה חסרה, אפליקציות Java/Electron). פענוח שגוי של המיקום או הגודל מבטל את כל ה-tiling, ו-build + core-checks לא יכולים לבדוק את זה. צריך לבדוק עם האפליקציה רצה מול כמה אפליקציות._
- [ ] **23. `AXWindow.focus`** (`:69`): לקרוא ל-`activate` רק אם נכשל.
  _דולג: `activate()` נשאר בכוונה כניסיון שני (ההערה ב-`focus`): מאז macOS 14 אפליקציה שאינה פעילה עלולה לקבל סירוב, וגם `AXFrontmost` לא תמיד מביא את האפליקציה קדימה, אפילו כשהוא מחזיר `.success`. צריך לבדוק עם האפליקציה רצה (מעבר בין מסכים, ⌃⌥Return) לפני שמוותרים עליו._
- [ ] **24. `Border.show`**: לדלג על order (`Border.swift:50`).
  _דולג: ה-order בשינוי מסגרת בלבד הוא מה שמחזיר את המסגרת מעל החלון אחרי ⌃⌥Return (zoom מזיז את החלון ומעלה אותו קדימה באותו צעד, וה-id לא משתנה). דילוג עליו ישאיר את המסגרת מתחת לחלון. צריך לבדוק עם האפליקציה רצה, או לעשות order רק כשסדר החלונות השתנה._

## ביצועים

- [x] `18e6f28` **25. `placeKey`** (`Manager.swift:185`): IPC של `displaySpaces` לכל חלון. להעביר `spaces` כפרמטר.
- [x] `01669d0` **26. `updateBorder` בכל אירוע** (`defer`, `:97`): לשמור את `showingKeys` במטמון.
- [x] `7f0c95f` **27. `reconcile`**: 2 קריאות IPC לכל חלון (`:317-318`). לאחד ל-batch.
  _בדיקת הקיום אוחדה לקריאה אחת (`Private.existingWindows`). את ה-Spaces של כל חלון אי אפשר לאחד: `CGSCopySpacesForWindows` עם כמה חלונות מחזירה את האיחוד שלהם. לכן הם נקראים רק לחלונות שעדיין קיימים: N+1 קריאות במקום 2N._
- [x] `802843a` **28. `dragTick` ב-30Hz** קורא ל-IPC של `currentKey` (`DragController.swift:75`). לקבע ב-`DragState`.
- [x] `d35d562` **29. תור snapshots מצטבר** (`WindowTracker.swift:234`): דגל `snapshotPending`.

## בדיקות

- [~] `824ccad` **30.** מכונת המצבים של `Manager` לא נבדקת. חסרים:
  - אינווריאנט `windows == keyOf == איחוד העצים`;
  - בדיקות ל-insert כשאין מקום, ל-`apply(.fill)` ול-resize;
  - fuzz עם seed ל-`LayoutTree`;
  - seam ל-AX/CGS.

  _חלקי: האינווריאנט נבדק ב-`assertInvariants` (DEBUG, `3b5db94`), ו-insert כשאין מקום ו-`apply(.fill)` ב-`noRoomChecks`. נוסף `layoutTreeFuzzChecks`: 40 seeds × 200 צעדים של insert/remove/swap/resize/makeRoom/flip/even splits, על מסכים גדולים וקטנים מדי. אחרי כל צעד נבדק שהעץ מחזיק בדיוק את החלונות הנכונים, וש-tiles לא יוצאים מהשטח ולא חופפים._
  _דולג: הוצאת `TilingState` מ-`Manager` ל-`KosmonavtCore` ו-seam ל-AX/CGS. זה refactor של כל מכונת המצבים, ויש בו החלטות עיצוב (מה עובר ל-core, איך נראה ה-seam). שינוי שגוי בו יופיע רק כשהאפליקציה רצה. צריך החלטה ובדיקה ידנית._

## סקירה שנייה (2026-12-24, שוחרר ב-0.8.2)

- [x] `8aa8505` **31. השהיה, מעבר ל-Free, מחיקת עץ ותחילת גרירה לא ביטלו retile שבתור.** נוסף `cancelRetiles`. בתחילת גרירה, רק retile שלא הסתיים (`appsLeft`) רץ שוב אחרי השחרור.
- [x] `8aa8505` **32. שחרור על חלון שנסגר רגע קודם השאיר מזהה מת בעץ.** `apply` וההחלפה בין מסכים מחזירות false כשחלון היעד כבר לא בעץ. בדיקות ב-`dropZoneChecks` (לא להחלפה בין מסכים).
- [x] `8aa8505` **33. `config.toml` לא קריא איבד את מצב Free.** `state.toml` מוחל גם ביציאות המוקדמות של `ConfigFile.load()`.

נשאר לבדוק ידנית עם האפליקציה רצה:
- [ ] השהיה מיד אחרי פתיחת חלון: החלונות נעצרים (חלון אחד שכבר בתנועה עוד עשוי לזוז).
- [ ] גרירה בזמן שחלונות מסתדרים: הם נעצרים, ומסתדרים אחרי השחרור.
- [ ] `config.toml` שאינו UTF-8 והפעלה מחדש: מסך Free נשאר Free (לגבות את הקובץ קודם).

## סבבי תיקון 1 ו-2 (2026-12-24, ב-commit אחד, לא שוחרר)

- [x] `72b50d4` **34. רישום התראות AX שנכשל לא נוסה שוב.** `watch` ו-`tryStart` בודקות את תוצאת הרישום. ראו גם פריט 42.
- [x] `72b50d4` **35. פיצול tile צר השאיר את כל ה-Space בלי מסגרות.** `insert` ו-`insertAtScreenEdge` מסרבות כשהתוצאה קטנה מ-40 נק', כולל ה-gap.
- [x] `72b50d4` **36. שינוי גודל משני צדדים באותו ציר** הזיז מחיצה אחת לפי מידות ישנות. עכשיו מהמחיצה החיצונית פנימה.
- [x] `72b50d4` **37. תיקונים קטנים:** watcher שנעצר לא מדווח פוקוס; קריאת `existingWindows` שנכשלה לא נחשבת "כל החלונות נסגרו"; החלפה בין מסכים לא תלויה במקום לפיצול; אפליקציה שהפכה לרגילה אחרי ההפעלה מנוהלת; hardened runtime ב-`build.sh`.

## סבב 3 (2026-12-24, עוד לא ב-commit)

- [ ] **38. טאבים של macOS: חלון של טאב מוסתר עלול להשאיר tile ריק. פתוח, לא אומת.**
  מהקוד: `reconcile` משאיר חלון קיים שרשימת ה-Spaces שלו ריקה, כי גם חלון חדש או חלון שיוצא ממסך מלא נראה כך לרגע. `reconcile` רץ רק אחרי החלפת Space, שינוי מסכים, ביטול הסתרה של אפליקציה, שחרור נעילה או שינוי Tile/Free, ולא במעבר בין טאבים.
  לא ידוע מהקוד מה macOS מחזיר לטאב מוסתר, ולכן אין תיקון, רק לוג: שורת `tabs?` חצי שנייה אחרי פוקוס או חלון חדש, ושורת `spaces: N kept, on no Space` ב-`reconcile`.
  **בדיקה:** build עם השינוי, מסך במצב Tile, חלון Finder אחד. ⌘T, ואז מעבר בין שני הטאבים 3 פעמים, 2 שניות בין פעולה לפעולה. אחר כך ⌘N (חלון רגיל, להשוואה) ומעבר בין שני החלונות. `grep -E "tabs\?|kept, on no Space|created|tile |untile" ~/Library/Logs/Kosmonavt.log | tail -40`.
  **מה מכריע** (החלק שאחרי `also tiled:`):
  - הטאב המוסתר `off-screen spaces=[] unlisted` והחלון הרגיל `on-screen spaces=[N] listed`: מאומת, והסימן בטוח. התיקון: אירוע הפוקוס מחליף בעץ את הטאב המוסתר בטאב הגלוי.
  - הטאב המוסתר `gone`, או שיש `untile` במעבר: macOS מוחק את החלון. לבדוק אם הטאב הגלוי מופיע `no tile`.
  - הטאב המוסתר `on-screen` או `listed`: הסימנים האלה לא מבדילים, וצריך סימן אחר.
  - אין שורות `tabs?` במעבר: או שאין אירוע פוקוס, או שלאפליקציה אין tile אחר. אם רואים tile ריק, חסר אירוע.
- [~] **39. זריקה מהירה של חלון השאירה אותו מחוץ ל-tile.**
  הסיבה: בזריקה קצרה (עד 100 מ"ש בבדיקה) macOS שולח את אירוע ההזזה 10–20 מ"ש אחרי השחרור, והכפתור כבר למעלה.
  תוקן: `MousePress` (ב-Core) זוכר את הלחיצה האחרונה, ממוניטור שרק מאזין. כפתור ששוחרר עד 0.5 שנ' לפני האירוע נחשב גרירה רק אם הלחיצה הייתה על אותו חלון והסמן זז לפחות 10 נק'. `mousePressChecks`.
  נבדק עם Finder (2026-12-24): 10 זריקות של 12–60 מ"ש ו-12 של 60–450 מ"ש חזרו כולן ל-tile. זום ב-⌥ + הכפתור הירוק, וחלון שזז לבד אחרי קליק, לא נחשבו גרירה.
  מגבלה: גרירה בתוך החלון (למשל סימון טקסט) וחלון שזז לבד תוך 0.5 שנ' מהשחרור ייחשבו זריקה, והחלון יחזור ל-tile.
- [x] **40. `resize`, `makeRoom`, `flipSplit` ו-`resetRatios` (⌃⌥=) השאירו tile קטן מ-40 נק'.** מסרבות ומשאירות את העץ כמו שהיה. `sliverChecks` ו-fuzz.
- [x] **41. חלון חדש צף כשה-tile שבפוקוס צר, גם כשיש מקום ב-tile הגדול.** `insert` בלי צד מבוקש מנסה גם את הגדול. `largestTileFallbackChecks`.
- [x] **42. רגרסיה מ-34:** חלון שרק חלק מההתראות שלו נרשמו לא נמצא ב-`known`, ואירוע הסגירה שלו נזרק. עכשיו הוא ב-`known` מרגע שהתראת הסגירה נרשמה. לא נבדק עם האפליקציה רצה.
- [x] **43. התצוגה המקדימה של החלפה בין מסכים הראתה חצי tile,** והשחרור נתן tile שלם. בדיקה ב-`dropZoneChecks`.
- [ ] **44. `Core.swift` מכיל רק הערה.** אפשר למחוק (`Package.swift` מצביע על תיקייה, לא על הקובץ): `git rm Sources/KosmonavtCore/Core.swift`. לא נמחק כי ה-shell של הסבב לא יכול למחוק קבצים.
- [ ] **45. מגבלה ידועה: ⌘-קליק על טאב בחלון שברקע.** (אומת עם Finder, 2026-12-24)
  הטאב מתחלף בלי שום אירוע, ולכן אין `takes the tile` והעץ מחזיק את הטאב המוסתר עד החלפת הפוקוס הבאה באפליקציה. בבדיקה החלון הגלוי נשאר במקום הנכון, כי טאבים של אותו חלון חולקים מסגרת.

---

**הערה (2026-12-20):** פריט 1 נבנה, עבר את `core-checks` ונכנס ב-`5a587e5`.
בסשן ההמשך היו זמינים רק `swift build`, `swift run core-checks` ו-git. את `scripts/b.sh` (בדיקת אפס אזהרות) לא היה אפשר להריץ, ולכן צריך להריץ אותו ידנית על כל ה-commits מכאן והלאה.

**הערה (2026-12-20, סשן שלישי):** פריטים 3, 5–12, 14, 16, 18–21 ו-25–29 תוקנו, ופריטים 22 ו-30 תוקנו בחלקם. כל תיקון נבנה (debug, ופריט 19 גם release) ועבר `core-checks`. בפלט ה-build לא היו אזהרות מלבד `ld: search path ... not found` של סביבת ה-Command Line Tools. כל התיקונים לא נבדקו עם האפליקציה רצה. לפני שחרור כדאי לנסות ידנית: Space switch, גרירה בין מסכים (כולל swap), יציאה ממסך מלא עם ⌃⌥←/→, סגירת אפליקציה, ואת ה-build של x86_64 ב-`build.sh` (פריט 19 הוסיף target של C).
