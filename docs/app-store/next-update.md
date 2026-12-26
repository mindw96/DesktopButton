# Mac App Store 1.4.0 (19) 심사 제출

macOS 13 이상 · 2026년 12월 26일 10:10:37 KST에 업로드하고 10:17 KST에 심사를 신청했습니다. [접수 기록](submission-status.json) · [빌드 및 업로드 방법](BUILDING.md) · [검증 기록](../../VALIDATION.md)

### 한국어 업데이트 설명

- 파일을 선택하고 스페이스바를 눌러 훑어보세요. 여러 파일을 선택하면 좌우 방향키로 넘겨 볼 수 있습니다.
- 격자 보기에서 이미지와 PDF를 썸네일로 확인하세요.
- 창을 열어 둔 동안 현재 폴더의 변경 사항이 자동으로 반영됩니다.
- 설정에서 폴더 창을 열고 닫는 전역 단축키를 지정할 수 있습니다.
- 우클릭으로 이름을 바꾸거나 다른 앱에서 파일을 여세요. ⌘C로 파일을, ⌥⌘C로 경로를 복사할 수 있습니다.
- 사이드바에서 즐겨찾기를 드래그해 순서를 바꾸세요.
- 큰 폴더의 정렬과 검색 성능을 개선했습니다.

### English release notes

- Select a file and press Space for Quick Look. Use the left and right arrows to browse a selection.
- See image and PDF thumbnails in Grid View.
- The current folder updates automatically while the panel is open.
- Set a global keyboard shortcut to open and close the panel.
- Right-click to rename an item or open a file in another app. Copy files with ⌘C or their paths with ⌥⌘C.
- Drag favorites in the sidebar to reorder them.
- Improved sorting and search performance in large folders.

### App Review notes

Folder In Bar 1.4.0 (build 19) is a macOS menu bar app. No sign-in is required. The Dock icon is hidden by default.

1. Click the folder icon in the menu bar, choose Connect Folder, and select a local test folder containing a PNG, a PDF, and a disposable text file.
2. Switch to Grid View. Click the PNG, Command-click the PDF, and press Space. Use the left and right arrows to switch between files. Press Escape to return to the panel.
3. Right-click the text file to try Open With, Copy Path, or Rename. Renaming changes the actual file and requires write access to the selected folder. Existing files are never overwritten.
4. Choose Settings > Keyboard Shortcut. This is off by default. Use an available combination of two or more modifier keys and a letter, then click Save. Press the shortcut to close and reopen the panel. Use Clear Shortcut to remove it.
5. Click Show Sidebar. Add two folders using + next to Favorites, then drag one favorite onto the other to change the order.

# Mac App Store 1.3.0 (17) 심사 제출

macOS 13 이상 · 2026년 12월 19일 23:24 KST에 업로드하고 23:27 KST에 심사를 신청했습니다. [접수 기록](submission-17.json) · [빌드 및 업로드 방법](BUILDING.md) · [검증 기록](../../VALIDATION.md)

### 한국어 업데이트 설명

- 사이드바의 즐겨찾기에 자주 쓰는 폴더를 추가하세요. 기존에 연결한 폴더는 기본 폴더로 유지됩니다.
- 폴더를 더블클릭하거나 사이드바에서 하위 폴더를 펼쳐 메뉴 막대 안에서 파일을 찾아보세요.
- 하단 경로 막대에서 폴더 이름을 클릭하면 여러 단계 위로 바로 이동합니다. 뒤로 가기와 앞으로 가기로 방금 본 폴더를 다시 열 수 있습니다.

### English release notes

- Add frequently used folders to Favorites in the sidebar. Your connected folder stays your main folder.
- Double-click a folder or expand the folder tree in the sidebar to browse files right from the menu bar.
- Click a folder in the path bar to jump up several levels. Use Back and Forward to revisit folders.

### App Review notes

Folder In Bar 1.3.0 (build 17) is a macOS menu bar app. No sign-in or sample account is required. The Dock icon is hidden by default.

1. Click the folder icon in the menu bar. Choose Connect Folder and select a test folder with nested folders and a file. Reopen the panel from the menu bar if needed.
2. Click Show Sidebar at the top left. Click + next to Favorites and choose a second folder. Click the main folder to return to it.
3. Expand a folder with its disclosure arrow, then click a subfolder name. You can also double-click a folder in the file list. Click an ancestor in the path bar at the bottom, then use Back to return. The ellipsis menu lists hidden path components.
4. To test optional access beyond the connected folders, click an enclosing folder outside the authorized scope. Cancel keeps the current location. Choosing Allow Access for that folder grants access until the app quits. This does not change the main folder or add a favorite.
5. Right-click a favorite and choose Remove from Favorites. The original folder and files remain intact.

# Mac App Store 1.2.1 (16) 배포 완료

macOS 13 이상 · 2026년 12월 18일 01:46 KST에 업로드하고 02:00 KST에 심사를 신청했습니다. [접수 기록](submission-16.json) · [빌드 검증 기록](../../VALIDATION.md)

### 한국어 업데이트 설명

- 검색 후 Return을 누르면 다음에 열릴 파일을 확인할 수 있습니다. 파일 종류와 오늘 수정한 항목을 함께 필터링하기도 쉬워졌습니다.
- 사진과 파일을 함께 담은 경우 이름이나 미리보기에서도 전체 모음을 드래그할 수 있습니다. 공유 메뉴에서 어떤 항목이 포함되는지 확인할 수 있습니다.
- 창 크기 조절 중 Esc를 누르면 이전 크기로 돌아갑니다. 작은 화면에서 조절한 뒤 큰 화면으로 돌아올 때 선호 크기를 더 정확하게 복원합니다.
- 마우스와 키보드 반응, 선택 표시 및 VoiceOver 동작을 개선했습니다. 종료 메뉴는 상단의 설정으로 옮겼습니다.

### English release notes

- Press Return after searching to see which file will open next. Combine file type filters with the Today checkbox.
- Drag a name or preview in the attachment tray to share the whole group. Share labels clarify which items are included.
- Press Esc while resizing to restore the previous size. Switching between displays now preserves your preferred dimensions more reliably.
- Improved pointer feedback, keyboard focus, selection indicators, and VoiceOver actions. Quit is now in Settings at the top of the panel.

# Mac App Store 1.2.0 (15) 심사 제출

2026년 12월 16일 23:31 KST에 심사를 신청했습니다. [접수 기록](submission-15.json)

macOS 13 이상 · 직접 배포판 0.5.0 (7)과 공통 기능 · [기능 설계 및 사전 검사](../OS-27.3.md)

### 한국어 업데이트 설명

- ⌘F로 파일 이름을 검색하고 이미지, PDF, 폴더, 오늘 수정한 항목으로 결과를 좁혀 보세요.
- 사진 앱에서 고른 사진과 폴더의 파일을 한 번에 다른 앱으로 드래그할 수 있습니다. macOS 27.3부터는 가로 사진과 세로 사진을 따로 고를 수 있습니다.
- 선택한 파일을 공유 메뉴에서 AirDrop 등으로 보내거나 Finder에서 위치를 확인할 수 있습니다.
- 단축어로 연결한 폴더, 오늘 수정한 이미지, PDF 목록을 바로 열 수 있습니다.

### English release notes

- Press ⌘F to search by filename and filter by images, PDFs, folders, or items modified today.
- Drag photos from Photos and files from your folder together into another app. On macOS 27.3 or later, you can also filter photos by landscape or portrait orientation.
- Share selected files through AirDrop or other macOS services, or reveal them in Finder.
- Use Shortcuts to open your connected folder, images modified today, or PDFs.

### 검증 범위

단축어는 앱을 전면으로 열고 목록을 표시합니다. 사진은 시스템 선택기에서 사용자가 직접 고르며, Finder에서 연결한 폴더 파일과 함께 전달할 수 있습니다. App Store 심사 자료에는 실제 사용과 검증을 마친 내용만 포함합니다.

# Mac App Store 1.1.1 (14) 업데이트 준비

로컬 실행 앱은 `build/Preview-1.1.1-build14/Folder In Bar.app`, Store용 패키지는 `build/AppStore/export-14/Folder In Bar.pkg`입니다. [빌드 검증 기록](../../VALIDATION.md)

### 한국어 업데이트 설명

- 연결한 폴더나 선택한 파일이 같은 경로의 다른 항목으로 교체되면 이를 감지합니다. 새로고침하면 교체된 파일의 선택이 해제되고, 원래 폴더를 확인할 수 없는 경우 다시 연결하도록 안내합니다.
- 이름순 목록은 파일을 여는 앱이나 최근 사용일을 조회하지 않아 더 빠르게 표시됩니다. 해당 정보는 그 기준으로 정렬할 때 읽습니다.
- 많은 파일을 드래그할 때 미리보기 아이콘을 최대 세 개 표시합니다. 선택한 파일은 모두 전달합니다.
- 작은 화면에 맞춰 줄어든 팝업은 큰 화면으로 돌아오면 사용자가 설정한 크기로 복원됩니다.

### English release notes

- Folder In Bar detects when another folder or file takes the place of the one you selected. Refreshing clears the selection for replaced files. If the original folder cannot be verified, you can reconnect it.
- Folders load faster when sorted by name. Default apps and last-opened dates are looked up when you sort by those fields.
- Dragging many files starts faster. The preview shows up to three icons and includes every selected file in the drop.
- When you switch back to a larger display, the panel returns to your preferred size.

## Mac App Store 1.1.0 (13)

2026년 11월 17일 23:56 KST에 기존 1.0.0 (8) 심사 건을 1.1.0 (13)으로 재제출했습니다. App Store Connect에서 **심사 대기 중**을 확인했습니다. [당시 접수 기록](submission-13.json)

## 추가 기능

한국어·영어 메뉴와 폴더 선택창, 오류 안내, 도움말, 접근성 문구를 제공합니다. macOS의 선호 언어 또는 앱별 언어 설정을 따르며 지원되는 선호 언어가 없으면 영어를 사용합니다. 언어 변경 후 앱을 종료하고 다시 실행하면 적용됩니다. 영어 항목 수는 단수·복수로 표시하며 파일명·폴더명·기존 설정 키와 저장값은 번역하거나 변경하지 않습니다.

팝업 상단의 위·아래 화살표 **정렬** 메뉴에서 이름·종류·크기·태그·응용 프로그램을 선택합니다. **날짜** 하위 메뉴에는 최근 사용일·추가된 날짜·수정일·생성일이 있습니다. 각 기준은 오름차순·내림차순을 지원하고, 목록·격자에 같은 순서가 적용됩니다.

기준과 방향은 폴더 새로고침·재연결·재실행에도 유지됩니다. 기존 사용자는 이름 오름차순으로 시작하며, 폴더 연결·보기 방식·창 크기·Dock·로그인 설정을 초기화하지 않습니다.

목록·격자에서 **한 번 클릭하면 선택**, **더블클릭하거나 선택 후 Return을 누르면 열기**로 동작합니다. 외부 앱으로 파일을 드래그하는 기능은 유지됩니다. 설정의 **아이콘 크기 → 작게 / 보통 / 크게**는 목록·격자 모두에 적용되고 다음 실행에도 저장됩니다. 기본값 “보통”은 기존 크기와 같습니다. 정렬 메뉴를 사용한 뒤 바깥을 클릭해도 창이 남던 문제를 수정하는 내용도 포함합니다.

- 이름·종류·기본 앱·태그 이름은 macOS 자연 정렬을 사용합니다.
- 응용 프로그램은 파일을 여는 기본 앱의 시스템 표시 이름입니다.
- 최근 사용일은 macOS 파일 메타데이터입니다. 파일을 읽은 시각으로 대체하거나 앱이 새 날짜를 기록하지 않습니다.
- 추가된 날짜 등은 파일시스템·Spotlight 상태에 따라 없을 수 있습니다. 값이 없는 항목은 정렬 방향과 관계없이 뒤에 표시합니다.
- 크기는 일반 파일의 바이트 수입니다. 폴더·패키지 내부의 전체 크기를 재귀 계산하지 않습니다.
- 태그는 태그 이름 목록을 비교하며 Finder의 색상별 그룹 배치를 복제하지 않습니다.
- 같은 값은 이름 자연 오름차순, 이어서 파일 경로 순으로 정렬합니다.

Store 개인정보 manifest에는 사용자 선택 파일의 날짜·메타데이터 접근 사유 `FileTimestamp / 3B52.1`을 추가했습니다. 정렬은 메타데이터를 읽으며, 빌드 12의 사용자 선택 폴더 쓰기 권한은 휴지통 이동에 사용합니다. [Apple의 필수 사유 API 안내](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype)

## App Store 업데이트 설명 초안 — 한국어

영어 지원과 함께 폴더를 더 편하게 살펴볼 수 있도록 개선했습니다.

- 한국어·영어 지원: Mac 또는 앱별 언어 설정에 맞춰 메뉴와 안내 표시
- 목록·격자에서 빈 공간을 드래그해 사각형 안의 파일을 선택한 뒤 다른 앱에 한 번에 첨부
- 선택한 파일·폴더를 확인 후 macOS 휴지통으로 이동
- 이름, 종류, 크기, 태그, 파일을 여는 기본 앱으로 정렬
- 최근 사용일, 추가된 날짜, 수정일, 생성일로 날짜 정렬
- 오름차순·내림차순 선택 및 다음 실행에도 정렬 설정 유지
- 한 번 클릭으로 선택하고, 더블클릭 또는 Return으로 파일 열기
- 목록·격자의 아이콘 크기를 작게·보통·크게 중 선택하고 저장
- 정렬 메뉴 사용 후 바깥을 클릭하면 폴더 창이 닫히도록 개선

## App Store 업데이트 설명 초안 — English

Folder In Bar now supports English and makes browsing your folder more convenient.

- English and Korean menus and messages, following your Mac or per-app language setting
- Drag from empty space in either view to select items in a rectangle, then drag the selected files into another app in one drop
- Select files and folders and confirm to move them to the macOS Trash
- Sort by name, kind, size, tags, or the default app that opens each file
- Sort by date last opened, date added, date modified, or date created
- Choose ascending or descending order and keep your sorting preference between launches
- Click once to select, then double-click or press Return to open
- Choose small, medium, or large icons in list and grid views
- Fixed the folder panel staying open after changing a sort option and clicking outside it

## 추가 심사 안내 초안

Version 1.1.0 supports English and Korean throughout the app, including the folder picker, settings, error messages, and accessibility text. The interface follows the preferred languages in macOS or the language chosen specifically for Folder In Bar. English is the fallback when none of the preferred languages is supported. To check either language, change the app language in macOS System Settings, then quit and reopen the app. Filenames and folder names are displayed as stored on disk, and existing folder access and saved settings are preserved. English item counts use singular and plural forms.

Choose “Connect Folder…” and select a sample folder, then use the up/down-arrow “Sort” menu in the header. “Name”, “Kind”, “Size”, “Tags”, and “Application” are available directly; “Date Last Opened”, “Date Added”, “Date Modified”, and “Date Created” are inside the “Date” submenu. Select “Ascending” or “Descending”, switch between “List View” and “Grid View”, refresh, and relaunch to verify that the selected order persists. Application uses the default application that opens each file. Missing metadata sorts last in both directions. Size applies to regular files; directory/package contents are not scanned recursively. Sorting reads metadata only from the user-selected folder and does not change file contents, tags, or dates.

In both list and grid views, a single click now selects an item without opening it. Double-click the item, or press Return after selecting it, to open it. Dragging files into another app remains available. In the Settings gear menu, open “Icon Size” and choose “Small”, “Medium”, or “Large”. Verify that the size changes in both views and is retained after relaunch. Medium keeps the previous default sizes. After changing a sort option, click outside the folder panel to verify that it closes; selecting a menu option or dragging a file should still work normally.

For build 13, connect a sample folder containing two files and a subfolder. In List View or Grid View, press on empty space and drag the selection rectangle across two files. Release, then drag either selected file into a destination that accepts multiple files. Check both attachments and the originals. With sample items selected, press Command-Delete. Cancel once, then repeat and confirm. Verify the items in Finder’s Trash. Earlier read-only connections can still be used to open and share files. To use Trash for that folder, choose “Reconnect Folder…” and select it again.

## 제출 전 확인

로컬 실행 앱은 `build/Preview-1.1.0-build13/Folder In Bar.app`입니다. Universal archive는 `build/AppStore/FolderInBar-1.1.0-13.xcarchive`, 서명된 PKG는 `build/AppStore/export-13/Folder In Bar.pkg`입니다. PKG 크기는 2,320,598바이트이고 SHA-256은 `abc892766668a88a8aebc90cbbd3e443b5f709f2ae0391e50380d0a3e54cbdc1`입니다.

1. 기존 1.0.0의 실제 심사·출시 상태를 확인합니다.
2. 이 개발 브랜치의 최종 변경을 검토하고, 추가 변경이 있었다면 다시 빌드·검증합니다.
3. 1.1.0 (13)의 로컬 검증 결과와 산출물은 [VALIDATION.md](../../VALIDATION.md)를 확인합니다.
4. 다음 업데이트를 제출할 때 버전·빌드 번호 중복 여부를 확인하고, 영어 지원을 포함한 스토어 소개·심사 메모·언어별 업데이트 설명에 위 내용을 반영합니다. 그때 빌드를 업로드·선택하고 저장값을 다시 확인한 뒤 제출합니다.

이번 개발 작업은 다음 업데이트 제출을 위한 준비이며, 자동 제출을 예약하지 않습니다.
