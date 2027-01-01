# Folder In Bar 검증 기록

## 1.5.0 (20) Mac App Store 심사 제출 (2027-01-02)

- 00:44:20 KST에 Xcode가 1.5.0 (20) 업로드 성공을 보고했습니다. Apple 처리 후 한국어와 영어(미국) 업데이트 설명, 심사 메모, 기존 스크린샷(한국어 2장, 영어 1장)과 빌드 20을 확인했습니다. 승인 후 모든 사용자에게 자동 출시, 기존 평가 유지로 설정했습니다.
- 00:48 KST에 macOS 앱 한 건을 제출했습니다. App Store Connect의 “1개의 항목 제출됨” 안내와 [Apple 심사 상세](https://appstoreconnect.apple.com/apps/6833273093/distribution/reviewsubmissions/details/2bacc579-e4ca-40ed-96e5-815385c068ab)에서 **1.5.0 (20) · 심사 대기 중**을 확인했습니다. [빌드 20 접수 기록](docs/app-store/submission-status.json) · [빌드 19 접수 기록](docs/app-store/submission-19.json)
- 앱 소스는 [30d8826](https://github.com/mindw96/DesktopButton/commit/30d882661b7bac683cae6f8639a59ba3a4b45a98)입니다. 로컬 소스 사본은 `.test-artifacts/submit-20/build20-sources.zip`입니다. 제출 전 Mac에서 `./script/check.sh`로 테스트 185개 및 Store 번들 검사를 통과했습니다.
- [GitHub Actions](https://github.com/mindw96/DesktopButton/actions/runs/53161009855)에서도 185개 테스트와 Store 1.5.0 (20) 번들 검사가 통과했습니다. SDK 26.5의 Darwin 모듈에서 누락된 `removefile.h`를 해당 SDK의 검사 과정에서만 명시적으로 불러옵니다. 앱 소스와 업로드한 바이너리에는 변경이 없습니다.
- GitHub Pages의 [배포](https://github.com/mindw96/DesktopButton/actions/runs/53160541662)가 완료된 뒤 [개인정보 처리방침](https://mindw96.github.io/DesktopButton/privacy.html)과 [고객 지원](https://mindw96.github.io/DesktopButton/support.html) 두 URL의 HTTP 200과 원본 파일 일치를 확인했습니다.

## 1.5.0 (20) 통합판 제출 준비 (2027-01-02)

기존 1.5.0 개발판에 1.6.0과 1.7.0으로 계획한 기능을 합쳤습니다. GitHub 직접 배포본은 유지했습니다. [업데이트 설명과 심사 메모](docs/app-store/1.5.0.md)

### 자동 검사와 실제 화면

- `./script/check.sh`에서 XCTest 185개가 실패 없이 통과했습니다. Store Release 1.5.0 (20) 임시 서명 번들 검사도 통과했습니다. 격리된 설정과 임시 폴더를 사용했습니다.
- 파일·폴더 교체, 재귀 검색 중 숨김 상태 변경, 날짜 경계, 한글 파일명 정규화, 읽기 전용 및 제거된 즐겨찾기, 재귀 복사, 이동 충돌, ZIP, 썸네일 캐시와 단축어 라우팅을 검사했습니다.
- 별도 Store Debug 앱과 샌드박스 수신 앱으로 `feature_smoke.sh`의 검색, 관리, 외부 드롭, 파일 명령, 폴더 탐색 및 혼합 첨부 시나리오를 실행했습니다. 파일명 입력 선택, 7일·30일 필터와 하위 검색, 상위 폴더에서 선택 복원, ⇧⌘N, ⌘D, ZIP 내용, 드래그 후 명시적 복사와 이동을 확인했습니다. 외부 앱이 제공하는 일반 파일과 드롭 시 만들어 주는 파일 모두 폴더에 도착했습니다. 호버로 폴더 진입, 고정 창 분리와 Esc, Quick Look의 크기·해상도와 열기·공유 버튼, 300개 이상 목록의 위치 유지, 생성한 사진과 두 폴더 파일의 혼합 전달, 사진 선택 창 닫기와 취소를 확인했습니다.
- `drag_smoke.sh`에서 목록·격자 사각 선택, 화면 가장자리 자동 스크롤, 드래그 취소, 다른 샌드박스로의 복수 파일 전달과 원본 바이트 보존, 휴지통 취소와 실제 임시 파일·폴더 이동, 같은 이름 교체를 검사했습니다. `localization_smoke.sh`의 영어와 한국어 UI 검사가 통과했습니다.
- 실제 메뉴 막대에서 테스트용 버튼을 식별하지 못해 그 위치에 드래그하는 단계는 건너뛰었습니다. XCTest에서는 NSStatusBarButton의 드롭 뷰에 테스트용 드래그 정보를 전달해 팝업을 처음 열기 전 복사와 이동 전용 요청 차단을 확인했습니다. 실제 iCloud 다운로드, Siri 음성 호출, 외부 공유 서비스 전송과 Intel Mac 실기는 미검증입니다.

### 배포 파일

- Apple Silicon용 로컬 미리보기는 `build/Preview-1.5.0-build20-combined/Folder In Bar.app`입니다. 별도 식별자 `com.onebutton.desktop.preview150combined`로 기존 미리보기와 분리하고 서명을 검사했습니다.
- `build/AppStore/FolderInBar-1.5.0-20.xcarchive`에서 `AppStore/ExportOptions.plist`의 로컬 내보내기 설정으로 `build/AppStore/export-20/Folder In Bar.pkg`를 생성했습니다. 설치 패키지 서명과 추출한 앱의 `script/verify_app_store.py --release` 검사를 통과했습니다. Apple Distribution 서명, 팀과 프로필, 샌드박스, 사용자 선택 파일 읽기·쓰기, 개인정보 manifest, Sparkle 및 이름 변경 helper 제외를 검사했습니다.
- 아카이브·dSYM·PKG 앱의 UUID가 양쪽 아키텍처에서 일치했습니다. arm64는 `DFD98FE5-CF62-35B7-BD04-87A7CDB7C4C2`, x86_64는 `31F86862-3AD1-393D-943D-0CB72150BC87`입니다. PKG의 SHA-256은 `08c0aac943ad4446d3d3fb36939e08b235d03871246826fb49305b223118bea4`입니다.
- 패키지의 한영 리소스에서 변경된 문자열 57개와 단축어 문구 5개씩을 원문과 대조했습니다. App Intents 메타데이터에서 동작 5개와 즐겨찾기 유형을 확인했습니다. 이후 업로드와 제출, Pages 게시 결과는 위 접수 기록에 정리했습니다.

## 1.5.0 (20) 로컬 개발판 (2026-12-27)

- GitHub Actions의 직접 배포판 테스트가 Store 앱을 호스트로 불러오던 문제를 해결했습니다. Store 모듈명과 Debug 제품명을 구분하고 Release 제품명은 유지했습니다. Finder가 확장자를 숨긴 환경에서도 패키지 파일명과 종류를 검증하며 손상된 PNG 테스트 데이터를 교체했습니다. [작업 브랜치의 검증 실행](https://github.com/mindw96/DesktopButton/actions/runs/52075517524)은 macOS SDK 26.5에서 기존 테스트 142개와 Store 1.4.0 (19) 검증에 통과했습니다. 이 실행에는 1.5.0 기능 변경은 포함되지 않았습니다.
- 이 Mac에서 `./script/check.sh`로 테스트 164개와 Store Release 1.5.0 (20) 번들 검사를 통과했습니다. 새 테스트 22개는 다른 폴더의 같은 이름 파일, 첨부 순서와 중복, 권한 해제와 파일·폴더 교체, 사진 미리보기, 용량 합계, 폴더별 설정과 위치 복원, 숨김 항목, 이름 선택 범위, 붙여넣기 충돌과 실패 시 임시 파일 정리를 다룹니다. 이미지 복사와 붙여넣기 검사는 별도 클립보드와 임시 폴더를 사용했습니다.
- Store Debug 테스트 앱에서 메뉴 막대 아이콘의 창 높이가 0인 상황을 재현했습니다. 이때 팝업을 열지 못하면 포인터가 있는 화면 상단을 기준으로 표시하도록 보완했습니다. 화면 검사 도구는 같은 손쉬운 사용 요소를 여러 번 방문하지 않고, 폴더 선택기의 포커스를 확인한 뒤 입력합니다.
- 화면에서 앱 전환 시 고정 창 유지와 고정 해제, 창을 닫을 때 고정과 숨김 표시 초기화, ⌘1·⌘2 전환, ⌘B로 다른 폴더의 파일 추가, 목록 선택과 첨부 모음 분리, 첨부 미리보기의 시작 위치와 이전 항목 이동을 확인했습니다. 폴더 트리와 경로 탐색, 즐겨찾기 순서 저장, 실시간 갱신과 300개 이상 항목의 스크롤 위치, 이름 변경 시 확장자 제외와 내용 보존, 텍스트 편집기로 열기, 단축키 설정 취소도 통과했습니다.
- 별도 샌드박스 수신 앱이 테스트 PDF를 미리 읽을 수 없음을 확인한 뒤 두 번 드래그했습니다. 첫 번째에는 선택한 PDF와 생성한 사진, 두 번째에는 명시적으로 담은 PDF·하위 폴더의 텍스트 파일·생성한 사진을 한 번씩 전달했습니다. 두 동작 모두 복사만 허용했고 수신 순서, 문서 내용과 PNG 수신을 확인했습니다. macOS 사진 선택기에서 닫기와 취소 후 기존 PDF 선택과 필터도 유지됐습니다. 개인 사진을 선택하거나 외부 서비스로 전송하지 않았습니다.
- 로컬 미리보기 `build/Preview-1.5.0-build20/Folder In Bar.app`는 별도 식별자 `com.onebutton.desktop.preview150`를 사용합니다. 임시 서명 검증에 통과했고, 한국어와 영어 리소스에서 새 문자열 21개씩을 원본 카탈로그와 대조했습니다. 배포판의 설정, Sparkle 피드, 1.4.0 심사 접수 기록은 그대로 두었습니다.

## 1.4.0 (19) Mac App Store 심사 제출 (2026-12-26)

10:17 KST에 macOS 앱 한 건을 제출했습니다. App Store Connect의 “1개의 항목 제출됨” 안내와 [Apple 심사 상세](https://appstoreconnect.apple.com/apps/6833273093/distribution/reviewsubmissions/details/a2d4051c-e8ba-437a-847a-75438a7ea79f)에서 **1.4.0 (19) · 심사 대기 중**을 확인했습니다. [접수 기록](docs/app-store/submission-19.json) · [이전 버전 접수 기록](docs/app-store/submission-17.json)

한국어와 영어(미국) 앱 설명, 업데이트 사항, 심사 메모를 저장했습니다. 기존 스크린샷은 한국어 2장, 영어 1장입니다. 승인 후 모든 사용자에게 자동 출시하며 기존 평가를 유지합니다.

- 소스 커밋은 `25821cd32758a2ad166bad9b8efb4ee839d85a50`입니다. 배포 직전 테스트 142개와 Store 검사에 통과했습니다. 아카이브 전후 96개 입력 파일의 SHA-256이 일치했습니다.
- `build/AppStore/FolderInBar-1.4.0-19.xcarchive`와 `build/AppStore/export-19/Folder In Bar.pkg`에서 추출한 앱의 arm64 및 x86_64 UUID가 일치했습니다. 설치 패키지 서명과 Apple 배포 서명·팀·프로비저닝 프로필을 검증했고 `script/verify_app_store.py --release`를 통과했습니다.
- 로컬 배포 PKG의 SHA-256은 `d5ee2e259358f8a4de829fc51ab971a54ea2b747323ddf17652160b7c0d68a06`, 소스 커밋 ZIP의 SHA-256은 `49e88b9e709b500e1e9522269651d6054abf71b5193eaf6b900ef69addbd0483`입니다.
- 같은 아카이브를 `AppStore/ExportOptions-Upload.plist`로 업로드했습니다. 10:10:37 KST에 Xcode가 Apple의 패키지 처리 시작과 업로드 성공을 보고했습니다.
- GitHub 호스팅 검사에서 XCTest의 암시적 의존성이 개발 인증서를 요구해 검사 스크립트에 임시 서명을 명시했습니다. 같은 이름의 Store용 디버그 라이브러리를 불러오는 문제는 테스트 단계에만 `ENABLE_DEBUG_DYLIB=NO`를 적용해 호스트 실행 파일에 직접 연결하도록 수정했습니다. 로컬에서 142개 테스트와 Store 검사를 다시 통과했습니다. 앱 코드와 배포 설정에는 변경이 없습니다.

## 1.4.0 (19) 로컬 개발판 (2026-12-25)

macOS 27.3.1, Xcode 27.3, Apple Silicon 환경에서 1.3.1 변경분을 포함해 검사했습니다. App Store용 버전만 변경했습니다. 직접 배포판 0.5.0 (7)과 공개 Sparkle 피드는 유지했습니다.

- `./script/check.sh`에서 142개 테스트가 모두 통과했습니다. 1.3.1 이후 추가한 15개는 미리보기와 썸네일, 폴더 감지, 파일 복사와 이름 변경, 단축키, 즐겨찾기 정렬을 다룹니다. 한글 이름으로 바꾼 파일의 선택을 복원하고, 이름 충돌·깨진 심볼릭 링크·읽기 전용 북마크·선택 후 파일 교체 시 기존 파일을 보호하는지 확인했습니다.
- App Store Release를 arm64와 x86_64로 빌드했습니다. `script/verify_app_store.py`로 임시 서명과 샌드박스 권한, 개인정보 보호 매니페스트, 언어 리소스, Sparkle과 이름 변경 도우미의 제외를 확인했습니다. 추가된 문자열 23개의 한국어와 영어를 컴파일한 리소스와 대조했습니다.
- `script/feature_smoke.sh RESULT_DIRECTORY TEST_APP --check-commands`에서 임시 PNG·PDF의 격자 썸네일, 스페이스바 미리보기, 다음 항목 이동, 팝업 복원, 검색 중 공백 입력을 확인했습니다. 우클릭으로 이름을 바꾼 이미지의 바이트가 일치하고, ‘다음으로 열기’에서 텍스트 편집기로 임시 문서가 열렸습니다. 단축키 충돌 안내·입력·취소도 검사했습니다.
- 같은 스크립트의 `--check-folders`에서 두 즐겨찾기를 드래그해 순서를 바꾸고 현재 위치와 재실행 후 순서를 확인했습니다. 기존 폴더 트리, 뒤로·앞으로, 경로 막대, 상위 폴더 권한 취소와 허용도 검사했습니다.
- 실시간 갱신에서 임시 경로의 `/var`와 이벤트 경로의 `/private/var`를 같은 디렉터리로 인식하도록 수정했습니다. 팝업에서 생성과 삭제 후 선택이 유지되고, `script/sort_smoke.sh`에서 기존 파일의 크기만 바꿔도 순서가 갱신되었습니다. 이벤트가 몰리거나 작업 중인 경우, 다른 폴더로 이동하거나 감지를 중단하는 경우는 단위 테스트에 포함했습니다.
- 303개 항목의 목록을 키보드로 스크롤하고 마지막에 파일 하나를 추가했습니다. 304개로 자동 갱신된 후 기준 행의 세로 위치 변화는 2포인트 미만이었습니다.
- 한국어와 영어로 설정·정렬·폴더 이동을 검사했습니다. 사진 창의 닫기와 취소, PDF와 사진의 동시 전달, 목록·격자 드래그와 사각형 선택, 네 파일의 이름과 바이트 보존, 휴지통 이동 및 취소, 같은 이름의 파일·폴더가 교체됐을 때의 보호 동작도 통과했습니다.
- 일반 UI 테스트에서는 전역 단축키를 등록하지 않습니다. 별도 임시 테스트 빌드에서 테스트 전용 설정과 클립보드로 ⌘C의 복수 URL, ⌥⌘C의 경로 두 줄을 검사했습니다. ⌃⌥⇧⌘7을 등록해 실제 팝업을 닫고 다시 열고 해제했습니다. 독립 실행 검사에서 같은 키의 중복 등록 거부와 해제 후 재등록을 확인했습니다.
- 로컬 미리보기는 `build/Preview-1.4.0-build19/Folder In Bar.app`입니다. 기존 앱과 설정이 섞이지 않도록 별도 식별자 `com.onebutton.desktop.preview140`을 사용한 arm64 빌드입니다. 코드 서명 검증 후 원본 빌드와 복사본이 일치함을 확인했습니다.

Intel Mac과 이전 macOS에서의 실행, 네트워크 볼륨, 실제 iCloud 미다운로드 파일은 확인하지 않았습니다. 이 단계에서는 로컬 임시 서명으로만 검증했습니다.

## 1.3.1 (18) 안정성 및 성능 개선 (2026-12-25)

macOS 27.3.1에서 Xcode 27.3으로 검사했습니다. App Store용 개발 빌드는 1.3.1 (18)이며 직접 배포용 버전과 업데이트 피드는 유지했습니다.

- 수정 전 임시 복사본에서 ‘오늘’ 필터와 사진 임시 폴더 관련 회귀 테스트 3개가 실패했습니다. 수정 후 통합 검사에서 기존 116개와 새 테스트 11개가 모두 통과했습니다. 같은 경로의 다른 파일, 폴더 권한, 선택 유지, 열기 중 이동과 중복 실행, 늦은 응답, 연결 실패 후 새로고침을 포함합니다.
- 5,000개 항목에서 정렬 방향과 검색어를 연속으로 변경해 마지막 입력이 반영되고 재조회가 발생하지 않음을 검사했습니다. 256개 이상은 정렬과 필터 계산을 메인 액터 밖에서 실행합니다. 이전 조회를 취소하면 파일 메타데이터를 읽는 도중에도 중단을 확인합니다.
- 로컬 텍스트 파일 1,000개의 기본 앱 포함 조회를 변경 전후 각 두 세트, 세트당 세 번씩 측정했습니다. 중앙값은 변경 전 401.3ms와 121.6ms, 변경 후 53.3ms와 85.0ms였습니다. 부하와 캐시 상태가 달랐고 팝업 표시 시간은 포함하지 않았습니다. 개별 파일의 기본 앱은 매번 확인하고 같은 앱의 표시 이름만 한 번의 조회 안에서 재사용합니다.
- 별도 번들 ID와 임시 폴더로 팝업과 기본 연결 복원, 즐겨찾기와 경로 이동, 트리 펼침과 하위 폴더 추가·삭제, 한영 메뉴, 정렬, 격자 크기, 검색과 키보드를 확인했습니다. 사진 선택 창의 닫기와 취소 후 기존 필터와 PDF 선택이 유지됐습니다.
- 샌드박스 수신 앱으로 목록과 격자에서 파일 16개를 9회에 걸쳐 전달했습니다. 각 묶음은 1~4개였고 파일명과 바이트가 일치했습니다. 생성한 사진과 PDF도 한 번에 전달했습니다. 실제 휴지통 검사는 임시 파일·폴더만 사용해 취소, 확인, 내부 파일과 비선택 원본 보존을 확인했습니다.
- 통합 검사 스크립트는 직접 배포용 Debug 테스트와 App Store용 Release 빌드를 실행합니다. 별도 범용 빌드에서 arm64와 x86_64, 샌드박스 권한, 한국어와 영어 리소스, Sparkle 제외를 확인했습니다. 27.3 이전 사진 기능 분기는 현재 SDK에서 조건을 강제로 지정해 빌드했습니다.

- 설치 앱과 구분하기 위해 메뉴 막대의 접근성 이름과 번들 ID를 바꾼 임시 복사본에서 Dock 표시, 재실행 후 상태 복원, 팝업 크기 변경을 확인했습니다. 가로 화면(1920×1080)에서는 Dock 표시를 켜고 끈 상태 모두 다른 앱의 전체 화면 위에서 메뉴 막대 아이콘으로 열기, 격자 전환, 크기 변경, Esc로 닫기까지 통과했습니다.
- 세로 화면(1080×1920)에서는 가려진 메뉴 막대 항목에서 QA 아이콘을 식별하지 못했습니다. 해당 앱 경로로 다시 열었을 때 Dock 표시 여부와 관계없이 전체 화면 유지, 격자 전환, 크기 변경과 닫기는 통과했습니다. 세로 화면의 아이콘 직접 클릭은 미확인입니다.

검증 범위는 로컬 임시 서명 빌드까지입니다. GitHub 호스팅 실행, 이전 운영체제 및 Intel 실기, 실제 로그인 등록, 네트워크 볼륨과 iCloud 전용 파일은 확인하지 않았습니다.

## 1.3.0 (17) 즐겨찾기, 폴더 트리와 경로 막대 (2026-12-19)

2026년 12월 19일 23:24:42 KST에 Xcode가 업로드 성공을 보고했습니다. App Store Connect에서 빌드 17을 연결해 23:27 KST에 macOS 1.3.0 한 건을 제출했고 [Apple 심사 상세](https://appstoreconnect.apple.com/apps/6833273093/distribution/reviewsubmissions/details/e4863c4c-3f6d-402d-9385-c9914e81765f)에서 **심사 대기 중**을 확인했습니다. [접수 기록](docs/app-store/submission-17.json) · [이전 버전 접수 기록](docs/app-store/submission-16.json)

한국어 및 영어(미국) 앱 설명과 업데이트 사항, 심사 메모를 저장했습니다. 기존 스크린샷은 한국어 2장, 영어 1장입니다. 승인 후 모든 사용자에게 자동 출시하며 기존 평가를 유지합니다. GitHub Pages에 게시된 개인정보 처리방침과 지원 페이지는 저장소의 HTML 두 파일과 일치했습니다.

소스 커밋은 `875814598a076740a8e5b8cb83468a0998121711`입니다. 앱과 프로젝트 관련 파일 56개의 SHA-256을 검사했습니다. `build/AppStore/FolderInBar-1.3.0-17.xcarchive`와 로컬 배포 패키지 `build/AppStore/export-17/Folder In Bar.pkg`의 arm64·x86_64 실행 파일 UUID가 일치했습니다. Mac 키체인에서 PKG 인증서 체인, Apple Distribution 앱 서명, 배포 프로필, 최소 macOS 13.0, 샌드박스 권한, 개인정보 매니페스트와 Sparkle 제외 여부를 검증했습니다.

macOS 27.3, Xcode 27.3에서 검사했습니다. 기존 배포판과 설정을 분리하기 위해 화면 검증에는 `FolderInBarAppStore` Debug 빌드와 별도의 테스트 번들 ID `com.onebutton.desktop.dragtest`를 사용했습니다. 버전 변경 후 Xcode 테스트 116개를 다시 실행했습니다.

- Xcode 호스팅 테스트 116개 통과, 실패 및 건너뜀 0개. 기본 폴더의 기존 읽기 전용 권한, 즐겨찾기 중복·이름 변경·제거, 상위 폴더 교체, 오래된 방문 기록, 심볼릭 링크와 패키지 차단, 단축어 시작 위치, 정렬 유지와 필터 초기화를 검사했습니다. 300 × 260pt에서 사이드바를 켠 경우와 끈 경우 모두 검색과 사진 모음을 표시하고 네 가지 시스템 화면 모드로 공유 버튼 배치를 확인했습니다.
- 경로 막대에서 두 단계 위로 바로 이동한 뒤 이전 위치로 돌아오고, 사이드바로 이동한 뒤 중간 경로를 눌러 해당 폴더를 열었습니다. 긴 경로의 생략 메뉴, 추가 접근 창에서 취소와 허용, 허용 후 같은 상위 폴더로 돌아가기, 기본 폴더와 즐겨찾기 보존을 별도의 샌드박스 앱에서 확인했습니다. 단위 테스트로 같은 이름이 반복되는 경로, 기존 기본 폴더 권한 재사용, 임시 접근 권한의 비영구성을 검사했습니다.
- `script/feature_smoke.sh RESULT_DIRECTORY TEST_APP --check-folders`에서 임시 폴더를 연결하고 더블클릭과 Return으로 두 단계 이동했습니다. 뒤로·앞으로·상위 이동과 사이드바 단축키, 트리 펼치기·접기, 같은 단계의 다른 폴더로 바로 이동, 외부에서 추가한 폴더 표시와 새로고침, 사이드바와 창 폭에 따른 격자 열 수를 확인했습니다. 앱 재실행 후 기본 폴더와 즐겨찾기 및 사이드바 표시 상태를 복원하고 현재 즐겨찾기를 제거한 뒤 원본 파일이 그대로인지 확인했습니다.
- 한국어와 영어로 사이드바와 즐겨찾기 메뉴, 폴더 선택, 정렬, 검색, 파일 선택 및 열기를 검사했습니다. 목록과 격자에서 사각형 선택, 선택 취소, 다른 샌드박스 앱으로 단일·복수 파일 전달, 임시 파일과 폴더의 휴지통 이동 및 취소도 확인했습니다. 생성한 사진과 임시 PDF를 동시에 전달해 수신 순서와 내용을 검사했습니다.

로컬 임시 폴더와 별도 테스트 앱을 사용했습니다. 배포판을 덮어쓰는 업그레이드, 네트워크 볼륨 및 iCloud 전용 항목의 복원은 검사하지 않았습니다.

## 1.2.1 (16) 조작과 접근성 개선 (2026-12-18)

macOS 27.3 (26C62), Xcode 27.3 (27C47), Apple Silicon에서 검사했습니다. 2026년 12월 18일 01:46:45 KST에 Xcode에서 App Store Connect 업로드 성공과 Apple의 패키지 처리 시작을 확인했습니다. 02:00 KST에 macOS 1.2.1 (16) 한 건을 제출했습니다. [Apple 심사 상세](https://appstoreconnect.apple.com/apps/6833273093/distribution/reviewsubmissions/details/a4312e8b-0101-470c-9532-be3132ee8966)에서 **심사 대기 중**을 확인했습니다. [접수 기록](docs/app-store/submission-16.json)

한국어와 영어(미국) 업데이트 설명과 빌드 16 심사 메모를 저장했습니다. 기존 스크린샷은 한국어 2장과 영어 1장입니다. 승인 후 모든 사용자에게 자동으로 출시하고 기존 평가를 유지하도록 설정되어 있습니다.

### 회귀 검사

- 앱 호스팅 단위 테스트 102개가 통과했습니다. 실패, 건너뜀, 런타임 경고는 0개입니다. 5개 검사를 추가해 작은 화면에서 크기 되돌리기, 취소한 드래그와 후속 입력, 마우스를 누른 뒤 선택을 확정하는 조건, 최소 크기의 공유 버튼 배치를 확인했습니다. 300 × 260pt에서 검색과 사진 모음을 함께 표시하고, 밝은 모드와 어두운 모드 및 각각의 고대비 모드로 호스팅한 뷰에서 공유 버튼이 영역을 벗어나지 않는지 검사했습니다.
- Xcode 빌드 중 두 앱 타깃이 `OneButton` 모듈 이름을 공유해 의존성 스캔 경고가 나타났습니다. 테스트용 Sparkle 객체 생성에는 사용 중단 예정인 초기화 메서드 경고가 있습니다. Store 배포 앱에는 Sparkle과 이름 변경 도우미가 없습니다.
- UI 검사는 별도 식별자 `com.onebutton.desktop.dragtest`의 Store Debug 사본과 임시 폴더를 사용했습니다. 화면 밖에 열리는 테스트 팝업은 실물 화면으로 옮긴 뒤 검사했습니다. 일부 검사에서 창 포커스와 시스템 폴더 선택기 응답을 기다리는 절차를 보완했습니다.
- 검색 후 Return으로 이동하면 첫 파일에 테두리가 표시되고 공유 버튼은 비활성 상태를 유지했습니다. 사진 한 장에 검색 결과가 임의로 추가되지 않았습니다. ⌘F 재입력, 두 단계 Esc, PDF와 오늘 필터, 첨부 개수별 공유 이름, 개별 제거와 모음 비우기를 검사했습니다.
- 사전 파일 읽기 권한이 없는 샌드박스 수신 앱이 임시 PDF 확장자 파일과 생성한 PNG를 한 번의 복사로 순서대로 받았습니다. 실제 시스템 사진 창에서 닫기와 취소 각각 같은 PDF 선택과 필터가 복원됐습니다. 이번 검사는 개인 사진을 선택하지 않았습니다. 시스템 공유 창은 별도 검사에서 테스트 파일로 열고 수신자를 지정하지 않은 채 취소했습니다.
- 창 크기를 바꿀 때 SwiftUI의 이전 크기가 실제 팝업에 남던 문제를 수정했습니다. 창 외곽 측정값은 시작 366 × 466, 조절 중 421 × 406, Esc 직후 366 × 466이었습니다. 이후 더 이동하고 마우스를 놓아도 원래 크기가 유지됐습니다. 다음 조절로 411 × 498을 확정하고 ⌘Q로 테스트 앱을 종료했습니다.
- 한국어·영어에서 폴더 선택, 파일 수, 설정과 정렬 메뉴, 목록과 격자의 한 번 클릭 선택 및 더블클릭 열기를 확인했습니다. 이름, 크기, 수정일 정렬, 확대된 격자에서 방향키와 Return, 새로고침과 재실행 시 설정 유지도 통과했습니다.
- 목록·격자에서 단일·복수 드래그, 사각형 선택과 취소, 목록 끝 자동 스크롤, 파일 4개 일괄 전달, 같은 이름의 교체 항목 선택 해제를 확인했습니다. 휴지통 이동을 취소했을 때 테스트 원본이 유지됐고, 확정했을 때는 임시 파일과 폴더 및 하위 내용만 휴지통으로 옮겨졌습니다.

### 로컬 배포 준비

- 실행용 개발 서명 앱은 `build/Preview-1.2.1-build16/Folder In Bar.app`입니다. 기존 1.2.0 실행본과 설치된 앱은 그대로 두었습니다.
- 제출용 아카이브는 `build/AppStore/FolderInBar-1.2.1-16.xcarchive`, 로컬 내보내기 결과는 `build/AppStore/export-16/Folder In Bar.pkg`입니다. PKG 서명과 패키지 내부 앱의 Apple Distribution 서명, 배포 프로필, arm64·x86_64, 최소 macOS 13.0, 샌드박스 권한 및 개인정보 매니페스트 검증을 통과했습니다. 두 언어의 일반 문자열 129개 키가 일치하며 항목 수 복수 규칙은 따로 포함됩니다.
- PKG SHA-256은 `b54ff451bf08150700e74158607ce6692d1641fa2a2a1504ed94bf36313b2196`입니다. 체크섬 파일은 같은 폴더의 `SHA256SUMS`입니다.
- 제출용 아카이브의 소스 커밋은 `85d83c5bf719f7005842af088b922f140cf3cdd9`입니다. 업로드 전에 빌드 당시의 파일 48개와 SHA-256이 모두 일치했고, 아카이브와 로컬 PKG 내부의 arm64 및 x86_64 실행 파일 UUID를 대조했습니다. Xcode 전송 기록은 `.test-artifacts/submit-16/upload.log`에 있습니다.
- 로컬 검사 결과는 `.test-artifacts/build16/` 아래의 `Bounds.json`, `bounds-*.log` 및 팝업 캡처에 있습니다. Intel Mac과 macOS 13 실기, 물리 모니터 간 이동, VoiceOver 음성 안내 및 외부 공유 서비스 전송은 이번 검사에 포함하지 않았습니다.

## 1.2.0 (15) 검색·공유·사진 모음·단축어 (2026-12-16)

macOS 27.3 (26C62), Xcode 27.3 (27C47), Apple Silicon에서 검사했습니다. [사용 방법](README.md#개발판-사용법)과 [업데이트 설명](docs/app-store/next-update.md)을 참조하세요.

### 사진 선택과 팝업 복원

- 실제 macOS 사진 선택기에서 초기 창 크기가 120 × 128pt로 줄어드는 문제를 재현했습니다. PhotosUI 컨트롤러를 연결한 후 콘텐츠 크기를 지정하도록 수정했습니다. 재검사에서 콘텐츠는 740 × 560pt, 제목 표시줄을 포함한 창은 740 × 592pt였습니다.
- 격리된 Store Debug 앱에서 임시 PDF를 선택하고 PDF 필터를 켰습니다. 사진 창의 닫기 버튼과 선택기 안의 취소 버튼을 각각 눌렀을 때 같은 PDF가 선택된 채 필터가 유지됐고 첨부 모음은 비어 있었습니다. `script/feature_smoke.sh`의 `--check-photo-window` 옵션으로 재검사할 수 있습니다. 이 옵션은 보관함의 항목을 선택하지 않습니다.
- 별도 실기 검사에서는 시스템 선택기에서 사진 한 장을 고른 뒤 취소하고, 다시 열어 한 장을 고른 뒤 추가했습니다. 두 경우 모두 팝업과 PDF 선택·필터가 복원됐습니다. 취소 시 사진은 0개, 추가 시에는 문서와 사진을 합쳐 2개가 드래그 준비 상태였습니다. 실제 사진은 즉시 모음에서 비웠으며, 외부로 전송하지 않았습니다. 개인 사진과 이름을 검사 로그나 캡처에 남기지 않았습니다.
- 별도 샌드박스 수신기로 전달하는 검사는 생성한 PNG와 임시 PDF 확장자 파일로 진행했습니다. 사전 읽기가 차단된 수신 앱이 한 번의 복사 동작으로 두 항목을 순서대로 받았습니다. 모음을 비우면 원본이 보존되고 휴지통 버튼이 복원됐습니다. 공유 창은 임시 PDF로 열고 수신자를 지정하지 않은 채 Esc로 닫았습니다.

### 회귀 검사와 빌드

- 직접 배포 타깃의 앱 호스팅 단위 테스트 **97개 통과**, 실패·건너뜀·런타임 경고 0개. 직전 90개에 새로고침과 검색 입력의 경합, 검색 후 선택 및 스크롤 대상, 임시 사진 손상·캐시 정리 관련 테스트 7개를 추가했습니다. 두 앱 타깃의 Swift 모듈 이름이 같아 Xcode 의존성 검사에서 테스트와 Store 타깃 사이의 경고가 한 건 출력됐습니다.
- 실제 화면에서 PDF·오늘 필터, 파일명 검색, 숨겨진 항목의 선택 해제, ⌘F 재입력, 두 단계 Esc와 사진만 담긴 상태에서 검색 후 Return을 확인했습니다. 첫 검색 결과를 자동으로 묶음에 넣지 않습니다.
- `script/drag_smoke.sh`에서 목록·격자 선택, 사각형 선택과 가장자리 스크롤, 드래그 취소, 한 번에 최대 4개의 테스트 파일 전달, 파일·폴더의 휴지통 이동 및 취소, 같은 경로의 대체 항목 차단을 확인했습니다. `script/sort_smoke.sh`와 `script/localization_smoke.sh`에서 정렬·아이콘 크기·키보드 이동·재실행 후 설정 복원과 한영 표시를 검사했습니다.
- Store용 개인정보 보호 매니페스트에 [앱 컨테이너 내 임시 파일 메타데이터 접근 사유](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons) `C617.1`을 추가했습니다. 사용자가 선택한 파일에 대한 `3B52.1`을 유지했습니다.
- 로컬 실행본은 `build/Preview-1.2.0-build15/Folder In Bar.app`입니다. Apple Development로 서명된 arm64 Debug 앱을 교체하기 전 기존 미리보기를 백업했습니다. 새 빌드와 실행본의 파일 19개 해시가 모두 일치하고 `script/verify_app_store.py`를 통과했습니다. 별도로 Store Release를 서명 없이 컴파일해 arm64 및 x86_64를 확인했습니다. 두 빌드의 최소 버전은 macOS 13이며 App Intents 동작 3개와 단축어 3개, 한영 호출 문구가 포함됐습니다.
- ChatGPT Mac 앱 26.1212.42035의 일반 모드에서 빈 임시 채팅을 열었습니다. 격리된 Folder In Bar 빌드 15의 ‘2개 함께 드래그’로 실제 한 페이지 PDF와 앱이 생성한 테스트 PNG를 한 번에 놓았습니다. 두 파일 모두 개별 미리보기와 제거 버튼이 나타났고 처리 표시가 사라진 뒤에도 두 첨부가 유지됐습니다. 메시지 입력란을 비워 둔 채 전송 전에 검사를 마쳤습니다. 검사 기록과 첨부 영역 캡처는 `.test-artifacts/feature-build15/recheck/chatgpt/`에 있습니다.
- 재검사 로그와 요약은 `.test-artifacts/feature-build15/recheck/`에 있습니다. 실제 iCloud 전용 사진 다운로드, AirDrop 전송, Siri 음성 호출과 단축어 앱 등록, Intel Mac 및 이전 macOS에서의 실행은 검증하지 않았습니다. 이 검증 단계에서는 배포를 진행하지 않았습니다.

### Mac App Store 제출 (2026-12-16 KST)

- 별도 Store 아카이브로 내보낸 `build/AppStore/export-15/Folder In Bar.pkg`의 설치 서명, 추출한 앱의 배포 프로필·서명·샌드박스·번들 ID·두 CPU 아키텍처와 개인정보 보호 매니페스트를 검사했습니다. 로컬 PKG의 SHA-256은 `58d235ff98c3f971fd9739fa2b395cb45a77ae928144177e98d58f2f49e52f36`입니다.
- 같은 아카이브의 업로드가 23:25에 완료됐습니다. 처리 완료 후 빌드 15를 선택하고 한국어 및 영어 업데이트 내용과 심사 메모를 저장했습니다. 23:31에 [심사 상세](https://appstoreconnect.apple.com/apps/6833273093/distribution/reviewsubmissions/details/d1d38939-8288-4b4e-a201-ae920d1211b5)에서 macOS 1.2.0 (15) 한 건이 심사 대기 중임을 확인했습니다. 12월 18일에 1.2.0 심사 승인과 배포 준비됨 상태를 확인했습니다.
- [제출 기록](docs/app-store/submission-15.json)과 함께 로컬 `.test-artifacts/submit-15/`에 업로드 로그, 패키지 검증 요약 및 소스 스냅샷을 보관했습니다.

## 1.1.1 (14) 파일 식별·대량 드래그·화면 크기 복원 (2026-11-18)

- Apple Silicon에서 단위 테스트 69개 통과, 실패·건너뜀 0개. 연결 폴더 이름 변경, 동일 경로 재사용, 기존 북마크 이관, 새로고침 전후 파일 교체, 다중 휴지통 작업 도중 부모 폴더 교체를 검증했습니다. 모니터 크기 왕복과 한 축만 직접 조절한 경우는 실제 팝업 크기 모델에 서로 다른 화면 크기를 입력해 검사했습니다.
- 샌드박스 Store Debug 앱과 수신 앱 사이에서 목록·격자 선택, 단일·복수 드래그, 사각형 선택, 드래그 취소, 열기, 휴지통 이동을 검증했습니다. 한 번에 파일 네 개를 드롭해 미리보기에 보이지 않는 네 번째 파일까지 원래 이름과 바이트로 도착했음을 확인했습니다. 같은 경로에서 파일을 교체하면 선택이 사라지고 폴더를 교체하면 대체 폴더의 항목이 표시되지 않았습니다. 실행 중인 사용자 앱과 분리하려고 GUI 테스트에만 별도의 번들 ID를 사용했습니다. 로그는 `.test-artifacts/build14/drag-final.log`와 `.test-artifacts/build14/sort-ui.log`입니다.
- 로컬 빈 텍스트 파일 1,000개로 이전·새 목록 생성 코드를 번갈아 세 번 실행한 결과, 이름순 조회·정렬이 중앙값 299ms에서 29ms로 줄었습니다. 로컬 파일 2,000개의 AppKit 드래그 항목 생성은 3회 측정에서 중앙값 40.06ms에서 0.208ms로 줄었습니다. 이 시간은 수신 앱의 파일 읽기나 전송 시간을 포함하지 않습니다.
- Universal archive와 PKG를 export했습니다. PKG의 Apple Installer 인증서 체인, 추출 앱의 코드 서명·프로필·권한·현지화·두 아키텍처를 확인했습니다. 로컬 사용자용 Debug 앱은 빌드 출력과 15개 파일의 해시가 일치합니다. PKG의 SHA-256은 `162b3e8680f85f2e2de9c3b18b16a348cab21913086b1e6c1f5d682743398989`입니다.

## 1.1.0 (13) 목록·격자 사각형 선택 (2026-11-15)

- 단위 테스트 60개 통과. 사각형을 어느 방향으로 그려도 부분적으로 겹친 항목을 선택하고, 칸 사이 여백과 마지막 행의 빈칸은 제외하는지 검사했습니다. 선택을 늘렸다 줄일 때 기존 선택과 ⌘·Shift의 조합도 검사했습니다. 결과는 `.test-artifacts/marquee-final-unit.xcresult`에 있습니다.
- Apple Silicon Mac의 Store Debug 앱에서 목록·격자별로 빈 공간 클릭, 드래그 중 선택 표시, Shift로 선택 추가, Esc로 이전 선택 복원, 선택한 사진과 문서를 한 번의 드롭으로 별도 샌드박스 앱에 전달하는 동작을 확인했습니다. 50개 항목을 추가한 목록에서는 아래쪽 가장자리에 마우스를 두면 화면 밖의 항목이 선택되고, 위쪽 가장자리로 되돌리면 올라가며 선택이 줄어들었습니다. 기존 파일 열기·휴지통 기능도 통과했습니다. 실행 기록은 `.test-artifacts/marquee-gui-204614.log`, 실제 팝업 화면은 `.test-artifacts/marquee-grid.png`입니다.
- 로컬 미리보기 `build/Preview-1.1.0-build13/Folder In Bar.app`과 테스트한 Debug 앱의 15개 파일이 일치합니다. Apple Silicon·Intel Universal 아카이브를 export하고, PKG의 설치 서명과 추출한 앱의 Store 배포 서명·권한·언어·아키텍처를 검증했습니다. [패키지 경로와 SHA-256](docs/app-store/next-update.md)

## 1.1.0 (12) 복수 드래그 및 휴지통 (2026-11-15)

- 단위 테스트 57개 통과. 선택 범위, 순서가 보존된 파일 URL, 오래된 읽기 전용 연결, 연결 폴더 밖의 항목 및 심볼릭 링크, 일부 항목의 실패 처리를 검사했습니다. 결과는 `.test-artifacts/multi-trash-final-unit.xcresult`에 있습니다.
- Apple Silicon Mac에서 Store Debug 앱과 별도의 읽기 전용 샌드박스 수신 앱을 사용했습니다. 목록·격자 각각에서 PNG와 TXT를 개별 및 한 묶음으로 드롭했습니다. 여섯 번의 드롭에서 수신한 파일명·바이트·해시와 원본 보존을 확인했습니다. 드래그 취소, 한 번 클릭 선택, 더블클릭 열기, ⌘A 전체 선택도 검사했습니다. 수신 앱은 ChatGPT를 포함한 개별 서비스의 형식·크기 제한을 검증하지 않습니다.
- 테스트 폴더에서 파일과 하위 폴더를 선택하고 삭제를 취소한 뒤, ⌘⌫로 다시 요청해 확인했습니다. 취소 시 원본이 남았고 확인 시 macOS 휴지통에서 두 항목과 하위 파일의 내용을 확인했습니다. 선택하지 않은 항목도 보존됐습니다. 실제 실행 기록은 `.test-artifacts/multi-trash-gui-203401.log`입니다.
- 로컬 미리보기는 `build/Preview-1.1.0-build12/Folder In Bar.app`입니다. GUI로 검사한 앱과 복사본의 15개 파일 해시가 일치합니다. Apple Silicon 및 Intel용으로 아카이브한 뒤 서명한 `build/AppStore/export-12/Folder In Bar.pkg`의 설치 서명과 추출 앱의 Store 배포 서명·권한·언어·아키텍처 검증을 마쳤습니다. 패키지 해시는 [다음 업데이트 준비 자료](docs/app-store/next-update.md)에 기록했습니다.

## 한국어·영어 지원: 1.1.0 (11) 개발·패키지 준비 (2026-11-12)

사용자가 확인한 범위에 따라 **다음 업데이트 개발·패키지 준비까지** 진행했습니다. 버전은 **1.1.0**, 빌드 번호는 **11**입니다. App Store 업로드·심사 제출·공개는 수행하지 않았으며, 기존 1.0.0 (8)의 제출 기록·메타데이터·심사 메모를 변경하지 않았습니다. 현재 심사 상태를 새로 조회한 것도 아닙니다.

앱 본체의 **79개 문구**를 한국어·영어 String Catalog로 제공하고, 시스템 권한 설명도 두 언어로 포함했습니다. 메뉴·정렬·아이콘 크기·폴더 선택창·오류·툴팁·접근성 문구가 대상입니다. 영어 항목 수에는 `0 items / 1 item / 2 items` 복수 규칙을 적용합니다. macOS의 선호 언어와 앱별 언어 선택을 따르며, 지원되는 선호 언어가 없으면 영어를 사용합니다. 기존 한국어 번역, 파일명·폴더명, 설정 저장 키와 파일 처리 동작은 유지했습니다. 직접 배포판의 이름 변경 도우미 안내 8개도 별도 한국어·영어 리소스로 구성했습니다. 기반 방식은 [Apple의 String Catalog 안내](https://developer.apple.com/documentation/xcode/localizing-and-varying-text-with-a-string-catalog)를 따릅니다.

- **단위 테스트 53개 통과, 실패·건너뜀·런타임 경고 0**. 새 검사 4개는 실제 앱 번들의 양 언어 키 일치·빈 번역, 메뉴·파일명을 포함한 오류 서식, 단수·복수, 권한 안내를 다룹니다. 기존 선택·정렬·아이콘 크기·드래그·설정 검사를 함께 실행했습니다. 결과: `.test-artifacts/localization-unit.xcresult`, `localization-unit.log`.
- **실제 Store Debug 앱의 영어·한국어 검사 통과**. 시작 화면·툴바, 정렬·날짜·설정·아이콘 크기 메뉴, 폴더 선택창, 빈 폴더와 1개·2개 항목 수, 원래 파일명, 목록·격자에서 한 번 클릭 선택 및 더블클릭 열기를 확인했습니다. 테스트 문서의 원본 바이트를 보존했습니다. 언어는 테스트 앱 실행 인수로만 지정하고 Mac 전체 언어 설정을 변경하지 않았습니다. 결과: `.test-artifacts/localization-smoke-result.json` 및 언어별 `localization-en-*.png`, `localization-ko-*.png`.
- 테스트 팝업이 화면 밖에 배치된 경우 접근성 정보로 해당 테스트 팝업만 물리 화면 안으로 옮기고 좌표를 확인한 뒤 입력했습니다. 이 검사는 메뉴 막대 아이콘 자체의 마우스 클릭이나 숨겨진 상태 막대 앵커 위치 검증과 구분합니다. 기존 UI 검사 헬퍼는 언어를 별도로 지정하지 않으면 한국어로 실행하도록 고정해, 실행 Mac의 언어 때문에 기존 라벨 검사가 바뀌지 않게 했습니다.
- 컴파일러가 추출한 앱 문구와 카탈로그를 대조해 번역 누락이 없음을 확인했습니다. `%@, %@`는 양 언어에 공통인 구두점 서식으로 구분했습니다. 테스트·archive 입력 **64개 파일**과 작업 폴더의 SHA-256 일치, 직접 배포 도우미의 양 언어 리소스 포함도 확인했습니다. 결과: `.test-artifacts/localization-key-coverage.json`, `localization-source-hashes.json`.
- **Apple Silicon + Intel Universal archive/export 성공**. PKG Installer 서명, 추출 앱의 Apple Distribution 서명·팀·프로필·앱 ID·읽기 전용 sandbox·개인정보 manifest·Sparkle 제외 및 양 언어 리소스를 `verify_app_store.py --release`로 검증했습니다. 로컬 archive: `build/AppStore/FolderInBar-1.1.0-11.xcarchive`. 패키지: `build/AppStore/export-11/Folder In Bar.pkg` (**2,114,546바이트**), SHA-256 `42b7d204f72a207cd238450e6d195315194a745bb6f8e8be3c6632b800c2821c`. 로그: `.test-artifacts/localization-archive.log`, `localization-export.log`, `localization-package-validation.json`.

로컬 미리보기 `build/Preview-1.1.0/Folder In Bar.app`을 빌드 11로 교체해 같은 경로에서 실행을 확인하고, 기존 빌드 10은 `build/Preview-1.1.0-build10/Folder In Bar.app`에 백업했습니다. 새 복사본의 서명과 테스트한 앱의 전체 파일 15개 해시가 일치합니다. 결과: `.test-artifacts/localization-preview-validation.json`. 다음 제출용 한국어·영어 업데이트 설명과 심사 안내는 [next-update.md](docs/app-store/next-update.md)에 준비했습니다.

양 언어 핵심 검사 통과 후 추가한 최소 300pt 폭 검사는 크기 조절 컨트롤의 접근성 값이 비어 있어 전체 통과로 판정하지 않았습니다. 이 부가 조건은 최종 스크립트에서 제거했으며 전체 시나리오를 다시 실행하지 않았습니다. `.test-artifacts/localization-minimum-width-attempt.log`에 마지막 시도를 보존했습니다. 공통 `localization-smoke.log`도 이 마지막 시도 로그로 덮어써졌으므로, 앞선 양 언어 전체 통과 근거는 보존된 `localization-smoke-result.json`과 당시 실행 출력·스크린샷입니다.

이번 실제 UI 검사는 Apple Silicon의 Store Debug 앱으로 수행했습니다. 실제 App Store 설치, Intel·이전 macOS 실행, VoiceOver 음성 출력, 직접 배포판의 영어 UI와 전체 화면·외부 앱 드래그는 다시 검사하지 않았습니다. 별도 언어 전환 메뉴나 추가 언어는 만들지 않았습니다.

## 클릭 동작·바깥 클릭 닫힘·아이콘 크기: 1.1.0 (10) 개발·로컬 검증 완료 (2026-11-11)

`codex/sorting-update`의 다음 Store 업데이트를 **1.1.0 (10)**으로 갱신했습니다. 목록·격자의 **한 번 클릭은 선택, 더블클릭 또는 선택 후 Return은 열기**로 동작합니다. 드래그와 접근성의 명시적 열기 동작을 유지합니다. 설정에 **아이콘 크기 → 작게 / 보통 / 크게**를 추가했고, 목록·격자에 적용하며 다음 실행에도 저장합니다. 보통은 기존 크기(목록 24pt·격자 48pt)이고, 작은 크기는 16pt·32pt, 큰 크기는 32pt·72pt입니다. 격자 열 수와 방향키 이동은 창 폭과 아이콘 크기를 함께 반영합니다.

정렬 메뉴를 사용한 후 다른 앱을 클릭하면 포커스만 바뀌고 팝업이 남는 현상을 기존 빌드 9에서 재현했습니다. 팝업이 표시된 동안 다른 앱의 마우스 누름을 관찰해 닫고, 팝업이 닫히거나 앱이 종료되면 관찰을 해제합니다. 자기 앱의 메뉴 선택·드래그 이동·마우스 놓기는 이 관찰 대상에 포함하지 않으며, 새 권한이나 키보드 이벤트 관찰을 추가하지 않았습니다.

- **단위 테스트 49개 통과, 실패·건너뜀·런타임 경고 0**. 새 검사는 크기별 열 수, 기존 기본값 호환, 좁은 폭, 마지막 행의 방향키 이동을 포함합니다. 결과: `.test-artifacts/feedback-unit.xcresult`, `feedback-unit.log`. 기존 의존성의 빌드 경고는 런타임 경고와 구분합니다.
- **수정 전·후 실제 외부 클릭 비교 통과**. 빌드 9는 일반 상태에서 닫혔지만 정렬 후에는 남았습니다. 빌드 10은 일반 상태·정렬 후·다시 열고 정렬 후·정렬 후 외부 오른쪽 클릭 모두에서 닫혔습니다. 자기 앱의 정렬 옵션을 고르는 동안은 팝업이 유지됐습니다. 별도 테스트 창의 실제 클릭과 팝업 접근성 창의 소멸로 확인했습니다. 결과: `.test-artifacts/popover-dismiss-before.json`, `popover-dismiss-after.json` 및 대응 로그.
- **목록·격자의 실제 클릭 검사 통과**. 한 번 클릭한 항목의 선택 표시와 열리지 않음, 더블클릭으로 해당 파일 열기·팝업 닫힘, 아이콘 크기에 따른 타일 높이와 열 수, 큰 아이콘의 방향키 이동 후 Return 열기를 확인했습니다. 정렬 9개 시나리오와 새로고침·재실행 후 정렬 및 큰 아이콘 설정 복원도 통과했습니다. 결과: `.test-artifacts/feedback-sort-smoke.log`, `feedback-sort-smoke-result.json`.
- **외부 앱 드래그 회귀 검사 통과**. 별도 sandbox 수신 앱으로 목록 PNG·TXT, 격자 PNG·TXT의 4회 드롭을 수행했습니다. 드롭 전 원본 읽기 차단, 드롭 후 파일명·바이트·해시 일치, 복사 전용, Esc 취소, 단일 클릭으로 열리지 않음·더블클릭 열기와 원본 보존을 확인했습니다. 결과: `.test-artifacts/feedback-drag-smoke.log`, `feedback-drag-smoke-result.json`.
- 실제 항목 클릭 검증 중 테스트 앱의 메뉴 막대 항목이 접근성 트리에 없는 경우에는 정확한 테스트 앱 경로를 다시 열어 같은 팝업을 표시했습니다. 팝업이 물리 화면 밖에 배치된 경우 테스트 창만 화면 안으로 옮긴 뒤 위치를 확인하고 검사했습니다. 화면 밖 초기 클릭은 무효로 제외했으며, 공통 클릭·드래그 헬퍼에는 모든 물리 화면의 좌표 범위를 검사하는 조건을 추가했습니다. 이 실행은 메뉴 막대 아이콘 자체의 실제 마우스 클릭이나 숨겨진 앵커의 팝업 배치를 검증한 것은 아닙니다.
- Store Debug와 **arm64 + x86_64 Universal archive/export 성공**. 최종 작업 폴더와 테스트·archive 입력의 SHA-256 manifest 50개 항목이 일치합니다. PKG Installer 서명 및 추출 앱의 `verify_app_store.py --release` 검증으로 Apple Distribution 서명, 팀·앱 ID·배포 프로필·읽기 전용 sandbox·디버깅 권한 제거·개인정보 manifest·Sparkle 제외를 확인했습니다. 결과: `.test-artifacts/feedback-source-hashes.json`, `feedback-archive.log`, `feedback-export.log`, `feedback-package-validation.json`.

기존 로컬 개발 앱을 `build/Preview-1.1.0-build9/Folder In Bar.app`에 백업하고, **`build/Preview-1.1.0/Folder In Bar.app`을 검증한 빌드 10으로 교체해 실행했습니다.** 복사 후 서명·Store 구성과 테스트한 앱의 실행 파일·Info.plist·개인정보 manifest의 일치를 확인했습니다. 테스트는 별도 설정과 임시 파일을 사용했고, 사용자 설정을 초기화하지 않았습니다. 임시 문서·테스트 앱은 정리했습니다. 결과: `.test-artifacts/feedback-preview-validation.json`.

제출 준비 archive는 `build/AppStore/FolderInBar-1.1.0-10.xcarchive`, 서명된 패키지는 `build/AppStore/export-10/Folder In Bar.pkg` (**2,104,359바이트**)입니다. PKG SHA-256은 `8b9c419ad255be42b24e6398ab87a28efcb7185176d9d6e0c3823cea1142e1f2`입니다. **App Store 업로드·심사 제출·공개는 하지 않았으며**, 기존 1.0.0 (8) 제출 기록·메타데이터·심사 메모는 유지합니다. 다음 제출 자료는 [next-update.md](docs/app-store/next-update.md)에 준비했습니다.

이번에는 Apple Silicon의 Store Debug 앱으로 해당 상호작용을 확인했습니다. 실제 ChatGPT 첨부, 전체 화면 드래그, VoiceOver 음성 출력, Intel·이전 macOS 실행과 전체 `ui_smoke` 시나리오는 다시 검사하지 않았습니다. 전체 화면 드래그의 과거 빌드 8 결과와 이번 결과는 구분합니다.

## 다음 업데이트 정렬 기능: 1.1.0 (9) 개발·로컬 검증 완료 (2026-11-11)

`codex/sorting-update` 브랜치에서 **다음 Mac App Store 버전 1.1.0 (9)**을 준비했습니다. 현재 제출한 1.0.0 (8)의 제출 기록·설정은 변경하지 않았고, 새 버전은 **App Store에 업로드하거나 심사 제출하지 않았습니다.** 다음 제출용 설명·심사 메모 초안은 [next-update.md](docs/app-store/next-update.md)에 있습니다. 지원·개인정보 HTML의 정렬 설명도 이 개발 브랜치에만 준비했으며 공개 Pages에는 배포하지 않았습니다.

상단 정렬 메뉴에서 이름·종류·크기·태그·기본 응용 프로그램과 날짜 하위 메뉴의 최근 사용일·추가된 날짜·수정일·생성일을 고릅니다. 오름차순·내림차순을 지원하며 목록과 격자에 같은 순서가 적용됩니다. 정렬 기준과 방향은 새로고침·재연결·재실행에도 유지됩니다. 기존 사용자의 기본값은 이름 오름차순입니다. 원본 파일을 변경하거나 기존 폴더·보기·Dock·로그인 설정을 초기화하지 않습니다.

- **단위 테스트 46개 통과, 실패·건너뜀·런타임 경고 0**. 모든 기준과 양방향, 누락값·동률·자연 정렬·태그 순서·결정성, 설정 저장·복원, 비동기 새로고침 중 기준 변경, 실제 파일 메타데이터·원본 보존 및 기존 드래그 검사가 포함됩니다. 결과: `.test-artifacts/sort-unit-2.xcresult`.
- **실제 Store Debug 앱 UI 검사 통과**. 이름 내림차순, 크기 양방향, 날짜 하위 메뉴의 수정일 양방향, 목록·격자 순서 일치, 새로고침·재실행 복원과 정렬된 파일의 일반 클릭 열기를 확인했습니다. 임시 파일 내용이 유지됐으며 정확한 테스트 문서와 앱을 정리했습니다. 결과: `.test-artifacts/sort-smoke.log`, `sort-smoke-result.json`.
- 파일 300개(PNG 150·TXT 150)의 모든 정렬 메타데이터를 백그라운드에서 읽는 일반 로컬 실측은 **첫 219.66ms, 반복 156.46/169.40ms**였습니다. 바이트와 수정일이 모두 유지됐습니다. 기본 키 열거는 14.36/7.40/8.75ms였습니다. 이는 App Sandbox·네트워크·iCloud 환경 성능 측정은 아닙니다. 결과: `.test-artifacts/sort-metadata-benchmark.json`.
- Store Debug 빌드 및 `verify_app_store.py` 검증 통과. `FileTimestamp / 3B52.1` 선언을 추가했고 사용자가 선택한 파일의 읽기 권한은 유지했습니다. 최근 사용일을 파일시스템 접근일로 대신하거나 새 날짜를 기록하지 않습니다.
- 최종 소스·테스트·프로젝트·Store 설정 **49개 파일**이 staging 입력과 동일함을 SHA-256으로 확인했습니다. 결과: `.test-artifacts/sort-source-hashes.json`.
- **arm64 + x86_64 Universal archive/export 성공**. PKG의 Installer 서명과 추출 앱의 Apple Distribution 서명, 배포 프로필·팀·앱 ID·읽기 권한·디버깅 권한 제거·개인정보 manifest·Sparkle 제외를 `verify_app_store.py --release`로 검증했습니다. 로그: `.test-artifacts/sort-archive.log`, `sort-export.log`.

로컬 실행용 개발 앱은 **`build/Preview-1.1.0/Folder In Bar.app`**에 복사하고 Store 구성·서명을 다시 검증했습니다. 테스트 전에 실행 중이던 기존 1.0.0 (8) 앱은 원래 임시 빌드 위치에서 다시 실행했습니다. 사용자가 개발본을 열 때는 기존 앱을 먼저 종료해야 합니다.

배포 준비 archive는 `build/AppStore/FolderInBar-1.1.0-9.xcarchive`, 서명된 패키지는 `build/AppStore/export-9/Folder In Bar.pkg` (2,076,935바이트)입니다. 패키지 SHA-256은 `506bf93eb08908c432168acbe965fe52c2e47d813fe465871817695d753fc08d`입니다. 실제 App Store 업로드·심사 제출·설치 검증은 후속 제출 시 진행해야 합니다.

일부 날짜·기본 앱 등 정보는 macOS·Spotlight·파일시스템에 따라 없을 수 있으며 양방향 모두 마지막에 표시합니다. 크기는 일반 파일만 다루고 폴더·패키지를 재귀 계산하지 않습니다. 실제 UI 검사는 이름·크기·수정일 중심이며, 나머지 기준은 단위 테스트와 일반 로컬 메타데이터 조회로 확인했습니다. Intel Mac 및 이전 macOS 실제 실행, iCloud 미다운로드 파일·네트워크 볼륨·대규모 폴더 성능은 이번 검사 범위에 포함하지 않았습니다.

## 파일 드래그 추가 및 Mac App Store 1.0.0 (8) 재제출 (2026-11-11)

목록의 행과 격자의 아이콘에서 파일을 다른 앱으로 드래그할 수 있습니다. 두 보기가 공유하는 버튼에 macOS 기본 드래그를 연결하고, 현재 연결한 폴더의 유효하고 읽을 수 있는 항목만 `NSItemProvider`로 제공합니다. 원래 파일명과 실제 파일 URL·형식별 데이터를 전달하며 원본 파일을 이동하거나 삭제하지 않습니다. 별도 드래그 라이브러리나 추가 권한은 사용하지 않습니다. 구현 계획은 [PLAN.md](PLAN.md), 빌드 소스는 `015a7c7f560b4a6d144e4b7b00e25dbb4d9e8324`입니다.

- 단위 테스트 **35개 통과, 실패·건너뜀·런타임 경고 0**. 새 검사는 파일명·URL·내용 전달, 연결이 바뀐 항목 및 범위 밖 항목 차단, 사라진 파일 차단, 폴더 URL과 원본 보존을 다룹니다. 결과: `.test-artifacts/drag-unit.xcresult`.
- 실제 Store Debug 앱에서 별도 sandbox 수신 앱으로 **목록 PNG·TXT, 격자 PNG·TXT 4회** 마우스 드래그를 수행했습니다. 수신 앱은 드롭 전에 원본을 읽지 못했고, 드롭 후에는 원래 파일명·바이트 수·SHA-256이 일치했습니다. 네 번 모두 `sourceMasks = 1`로 복사만 허용했습니다.
- Esc로 취소하면 파일이 전달되거나 열리지 않았고, 일반 클릭은 기존처럼 TextEdit에서 파일을 열었습니다. 모든 원본 파일의 바이트가 유지됐으며 테스트 문서와 앱을 정리했습니다. 결과: `.test-artifacts/drag-smoke-final.log`, `drag-smoke-result.json`.
- **Dock 끔·목록 보기, Dock 켬·격자 보기** 각각에서 전체 화면 수신 앱으로 PNG 드래그가 통과했습니다. 드래그 이벤트마다 전체 화면 상태와 수신 창의 표시를 확인했고, 파일명·해시·복사 전용 동작·원본 보존도 통과했습니다. 결과: `.test-artifacts/fullscreen-drag.log`, `fullscreen-drag-result.json`.
- 실제 ChatGPT 첨부 화면은 **미검증**입니다. 이 Mac의 설치본은 `com.openai.codex`로, 별도 창에서 첨부 영역을 안정적으로 지정하지 못해 드롭 전에 중단했습니다. 새 테스트 창만 닫고 기존 창을 보존했습니다. 파일 드롭·메시지 전송은 모두 0회입니다. 결과: `.test-artifacts/chatgpt-drag-result.json`.
- 최종 archive 입력 **38개 파일**의 SHA-256 일치를 확인했습니다. **arm64 + x86_64 Universal** archive와 Store export가 성공했고, PKG 서명 및 추출 앱의 `script/verify_app_store.py --release`가 통과했습니다. Apple Distribution 앱 서명, Installer 배포 서명, 팀·앱 ID·배포 프로필·읽기 전용 sandbox·디버깅 권한 제거·Sparkle 제외를 확인했습니다.
- 최종 archive: `build/AppStore/FolderInBar-1.0.0-8.xcarchive`. 검증 패키지: `build/AppStore/export-8/Folder In Bar.pkg` (1,988,579바이트), SHA-256 `7be58bf06d7de6c6939491ca220ad41f8e4a356dedc95927f6327354bf865d98`. 같은 archive의 업로드 성공과 App Store Connect 빌드 8의 **제출 준비 완료**를 확인했습니다. 로그: `.test-artifacts/drag-archive.log`, `drag-export.log`, `drag-upload.log`.

기존 빌드 7 제출 `4f100152-4fee-44d5-a042-5043c5647261`을 취소한 뒤 빌드 8로 교체했습니다. 드래그 사용법이 포함된 소개 문구·설명·심사 메모를 저장하고, 페이지를 새로고침한 뒤 파일 원문과의 일치를 확인했습니다. 스크린샷 2장, 기존 심사 연락처, 로그인 불필요와 승인 후 자동 공개 설정도 유지됐습니다. [개인정보처리방침](https://mindw96.github.io/DesktopButton/privacy.html)과 [지원 페이지](https://mindw96.github.io/DesktopButton/support.html)에 사용자 지정 대상 앱으로의 파일 전달을 반영하고, 공개 HTML과 저장소 파일의 일치를 확인했습니다.

**2026-11-11 13:42 KST에 정식 재제출을 완료했습니다.** 새 제출 ID는 `300e1df9-cc84-4dbe-a400-e22743269327`입니다. 제출 직후 “1개의 항목 제출됨” 안내와 [새 심사 기록](https://appstoreconnect.apple.com/apps/6833273093/distribution/reviewsubmissions/details/300e1df9-cc84-4dbe-a400-e22743269327)의 **1.0.0 (8) · 심사 대기 중**을 각각 확인했습니다. 공개 상태 기록은 [submission-status.json](docs/app-store/submission-status.json), 로컬 확인 기록은 `.test-artifacts/drag-review-submission-confirmed.json`입니다. **심사 승인과 App Store 공개는 아직 완료되지 않았습니다.**

테스트는 별도 설정과 임시 파일로 진행했으며, 종료했던 기존 `build/export/Folder In Bar.app` (0.4.0 build 6)을 다시 실행했습니다. 현재 공개 GitHub ZIP·DMG·Sparkle 버전 0.4.0에는 이번 드래그 기능이 아직 포함되지 않습니다. 이번 기능은 단일 항목을 외부 앱에 전달하며, 대상 앱의 지원 형식·크기·드롭 위치 제한을 따릅니다. 실제 App Store 설치 및 Intel Mac·이전 macOS 버전 실행은 이번 검사에 포함하지 않았습니다.

## Mac App Store 1.0.0 (7) 심사 제출 완료 (2026-11-11)

Mac App Store 전용 `FolderInBarAppStore` target/scheme을 추가했습니다. 기존 GitHub 배포판 `OneButton` target과 공개 버전 **0.4.0 (6)**, Sparkle 피드는 유지합니다. Store판은 **1.0.0 (7)**, bundle ID **com.onebutton.desktop**, 팀 **4J7HGK26PF**입니다.

- Store 빌드에서 Sparkle 의존성·프레임워크·업데이트 UI·SU 설정과 이름 변경 helper를 제외했습니다. Sandbox, 사용자가 선택한 파일 읽기, 앱 범위 bookmark만 사용합니다.
- `PrivacyInfo.xcprivacy`에 데이터 수집·추적 없음과 자체 설정용 UserDefaults 사유 `CA92.1`을 선언했습니다. 개인정보처리방침·지원 링크를 Store 설정 메뉴에 추가했습니다.
- Store Debug 빌드 성공. 같은 DerivedData에서 직접 배포판 → Store판으로 전환한 뒤에도 출력 번들이 섞이지 않음을 확인했습니다.
- 기존 단위 테스트 **31개 통과, 실패 0, runtime warning 0**: `.test-artifacts/store-direct-regression-2.xcresult`.
- 실제 Store Debug 앱으로 임시 폴더 연결, 격자·목록 보기, 개인정보·지원 메뉴와 업데이트 메뉴 제외를 확인했습니다. 사용자 실제 폴더·로그인 설정을 변경하지 않았습니다. 스토어 이미지 2장은 실제 화면을 촬영한 **1440×900 JPEG**입니다: `docs/app-store/screenshots/`.
- 최종 소스와 staging 입력 **35개 파일**의 SHA-256 일치를 확인하고 **arm64 + x86_64 Universal archive**를 생성했습니다. `.test-artifacts/app-store/archive-source-hashes.json`, `archive-final.log`에 기록했습니다. 아카이브: `build/AppStore/FolderInBar-1.0.0-7-final.xcarchive`.
- Archive의 기본 번들 검증과, export한 PKG에서 추출한 최종 앱의 **`verify_app_store.py --release` 검증**이 모두 통과했습니다. 앱은 **Apple Distribution: Dongwook Min (4J7HGK26PF)**, 설치 패키지는 **3rd Party Mac Developer Installer: Dongwook Min (4J7HGK26PF)**로 서명됐습니다. 배포 프로필의 팀·앱 식별자, Universal 구성, sandbox 권한과 디버깅 권한 제거를 확인했습니다.
- 사용자 Xcode 로그인 후 Store export·PKG 검증·업로드가 성공했습니다. 로그: `.test-artifacts/app-store/export-final.log`, `upload-final.log`. 로컬 검증 패키지: `build/AppStore/export-final/Folder In Bar.pkg`, SHA-256 `9fd43729d016a5bc84c742e7d1331b2ea9b8d37783fca8f0ee2e5095258a11b3`. 업로드는 검증한 동일 archive에서 수행했습니다.

[App Store Connect 앱 6833273093](https://appstoreconnect.apple.com/apps/6833273093/distribution/macos/version/inflight)을 생성하고 1.0.0 소개 문구·키워드·지원 URL·심사 메모·로그인 불필요·승인 후 자동 공개 설정 및 스크린샷 2장의 저장을 확인했습니다. 사용자는 무료 배포와 승인 후 자동 공개를 선택했습니다. 한국어 부제와 Utilities 카테고리를 저장했으며, 가격 175개 지역 모두 0.00 및 사용 가능 여부 175개 모두 “앱 출시 후 사용 가능”을 저장 후 다시 확인했습니다. 사용자가 승인한 기존 심사 연락처, 로그인 불필요 응답과 영문 심사 메모를 저장하고 새로고침 후 원문 일치를 확인했습니다. 개인정보 **데이터 수집 안 함**을 게시하고, 타사 콘텐츠 없음·연령 등급 **4+** 응답도 저장 후 재확인했습니다. 연락처 값은 저장소나 검증 파일에 보관하지 않았습니다.

**2026-11-11 12:28 KST에 정식 제출 기록의 “심사 대기 중”과 빌드 1.0.0 (7)을 확인했습니다.** 제출 ID는 `4f100152-4fee-44d5-a042-5043c5647261`이며 [심사 접수 기록](https://appstoreconnect.apple.com/apps/6833273093/distribution/reviewsubmissions/details/4f100152-4fee-44d5-a042-5043c5647261)에서 확인할 수 있습니다. 제출 직후 “1개의 항목 제출됨”도 확인했습니다. 공개용 상태는 [submission-status.json](docs/app-store/submission-status.json), 로컬 증거는 `.test-artifacts/app-store/review-submission-confirmed.json`에 있습니다. **심사 승인 및 App Store 공개는 아직 완료되지 않았습니다.** 승인되면 설정에 따라 자동 공개됩니다.

GitHub Pages의 [개인정보처리방침](https://mindw96.github.io/DesktopButton/privacy.html)과 [지원 페이지](https://mindw96.github.io/DesktopButton/support.html)를 공개하고, 내려받은 본문과 저장소 HTML의 일치를 확인했습니다. 기존 직접 배포판 공증·ZIP/DMG·Sparkle 릴리스에는 변경이 없습니다.

실제 App Store 설치본으로 교체한 뒤의 폴더 권한·로그인 상태 유지, Intel Mac/macOS 13–26 실행은 이번 준비 단계에서 확인하지 않았습니다. Store 배포 절차는 [BUILDING.md](docs/app-store/BUILDING.md)에 있습니다.

## 0.4.0 실제 앱 파일명 이전과 Dock 표시 (2026-11-11)

버전 **0.4.0 (build 6)**입니다. 기존 Sparkle 설치 경로가 `OneButton.app`이면 새 앱의 첫 실행에서 같은 폴더의 `Folder In Bar.app`으로 이름을 바꿉니다. 메인 앱의 sandbox, bundle ID, 서명 팀, Sparkle 키·피드와 기존 설정 키를 유지합니다. **설정 → Dock에 아이콘 표시**를 추가하고 선택을 저장하며 Dock 클릭으로 기존 팝업을 엽니다.

- 단위 테스트 **31개 통과, 실패 0, 런타임 경고 0**. 결과: `.test-artifacts/migration-dock-unit-shipping.xcresult`. 이전 작업의 실행 지연을 피하려고 제품 소스·테스트·리소스·프로젝트 해시를 확인한 전체 임시 복사본에서 실행했습니다.
- 파일시스템 검증 **7개 통과**: inode·내용 보존, 검사 후 동명 대상 생성, 원본 교체, 원본 symlink, dangling 대상 symlink, 사용자 지정 앱명 제외, 디렉터리 목록 읽기 없이 검색·쓰기 권한만으로 rename. 검사 코드는 `FolderNameMigrationHelper/Tests/MigrationFileSystemChecks.swift`입니다.
- 별도 고유 bundle ID의 Developer ID 서명·sandbox 테스트 앱에서 로그인 enabled → 동일 파일시스템 이름 변경 → 새 경로 실행 후 enabled 유지와 BTM 대상 URL 갱신을 확인했습니다. 재등록 없이 같은 BTM UUID가 유지됐고, 테스트 등록은 마지막에 해제했습니다. 실제 로그아웃은 수행하지 않았습니다.
- UI 검증 중 이미 `.accessory`인 앱에 같은 정책을 다시 적용하면 오류 안내가 발생할 수 있음을 확인했습니다. 정책이 이미 일치할 때 호출을 생략하도록 수정하고 accessory/regular/prohibited 상태의 회귀 테스트를 추가했습니다.
- 실제 실행에서 sandbox 호출자의 NSWorkspace 실행 인자가 무시되는 것을 확인했습니다. Helper가 자신의 enclosing bundle과 서명으로 대상을 직접 찾고, 메인 앱이 helper 실행 성공 후 스스로 종료하도록 수정했습니다. Helper는 관리자 권한이나 Automation 권한을 요구하지 않습니다.

Dock 정책을 regular에서 accessory로 바꾼 뒤 팝업이 다른 앱의 전체 화면에 나타나지 않는 문제를 실제로 재현했습니다. 팝업 backing window에 다른 앱의 전체 화면·Spaces에 참여하는 정책을 지정하여 해결했습니다. 앱을 강제로 활성화하거나 전체 화면을 나가는 우회는 사용하지 않았습니다.

최종 UI 회귀 검사에서 Dock 기본 숨김·표시 토글·실제 Dock 클릭·같은 팝업 유지·재실행 복원·다시 숨기기, 폴더 연결·목록·격자·파일 열기·크기 조절·복원을 확인했습니다. **Dock off/on 각각 다른 앱의 전체 화면에서 팝업 열기·격자 전환·실제 크기 조절·Esc 닫기와 전체 화면 유지가 통과했습니다.** 로그: `.test-artifacts/dock-native-ui-6.log`.

서명 앱의 격리 복사본에서 `OneButton.app`이 사라지고 `Folder In Bar.app`의 새 프로세스가 실행됐으며, 기존 bookmark·보기·크기·Dock 설정의 동등성과 연결 폴더의 실제 파일 읽기를 확인했습니다. 저장한 NSRunningApplication 종료 상태가 갱신되지 않은 사례를 관찰하여 검증 코드와 helper 모두 커널 PID 상태를 확인하도록 보완했습니다. 결과: `.test-artifacts/migration-success-diagnostic.log`, `migration-local-result.json`.

최종 Release Universal archive/export와 앱·DMG 공증, staple, Gatekeeper, Sparkle EdDSA 검증이 통과했습니다. 메인 앱의 sandbox·읽기 전용 폴더 권한과 helper의 별도 서명·동일 Team·추가 entitlement 없음·Universal 아키텍처를 확인했습니다. ZIP과 DMG의 메인 앱·helper·아이콘·metadata가 일치하며 Applications 바로가기도 확인했습니다. 배포 로그는 `.test-artifacts/release-0.4.0-shipping.log`입니다.

- 앱 공증: `408c7655-7066-480f-bc3c-c0a39c5f71f0` — Accepted, issues 없음.
- DMG 공증: `a340805f-54a6-4566-8a89-2200d6b66ce4` — Accepted, issues 없음.

```text
915c4973070cc95597ec0f50bca02009a2c8426498da0d902f8fc514f51437c0  FolderInBar-0.4.0.zip
a16d940315f7499eae72fb0e6507dfea402678d8df6b0ec62b76b53bf955bc9f  FolderInBar-0.4.0.dmg
```

[GitHub Release v0.4.0](https://github.com/mindw96/DesktopButton/releases/tag/v0.4.0)을 공개했습니다. 릴리스 소스 커밋은 `215c1b7`입니다. 공개 ZIP·DMG·SHA256SUMS를 인증 없이 다시 내려받아 로컬 최종본과 바이트·해시가 같고, 공개 앱의 서명·staple·Gatekeeper와 공개 DMG의 staple이 유효한 것을 확인했습니다. 공개 피드 커밋 `a607a17`의 raw URL이 로컬 피드와 같고, build 6·0.4.0·ZIP URL·크기 및 공개 ZIP의 EdDSA 서명이 유효한 것을 확인했습니다.

**공개 구버전 → 0.4.0 자동 업데이트 두 경로가 통과했습니다.**

| 이전 버전과 설정 | 이전 PID → 새 PID | 결과 |
| --- | --- | --- |
| OneButton 0.2.2, 로그인 자동 실행 ON | 22134 → 22176 | 새 파일명·실행 경로, ON 유지·승인 대기 없음, 설정·폴더 복원, 최신 버전 확인 PASS |
| Folder In Bar 0.3.0을 기존 OneButton.app 경로에 설치, 로그인 자동 실행 OFF | 21821 → 21876 | 새 파일명·실행 경로, OFF 유지, 설정·폴더 복원, 최신 버전 확인 PASS |

두 검사 모두 실제 공개 feed 안내 → 다운로드 → 설치 → 재실행을 거쳤고 `OneButton.app` 경로 소멸과 `Folder In Bar.app` 경로의 새 PID·실행 파일을 확인했습니다. `desktopBookmark`, `desktopLayout`, `popoverWidth`, `popoverHeight` 네 키가 전후 존재하고 값이 같았습니다. 기존 연결 폴더를 실제로 읽었으며 파일 항목 35개의 식별자 집합도 같았습니다. 설정 값과 파일 식별자는 메모리에서만 비교했습니다.

업데이트로 설치된 두 앱의 실행 파일·helper·아이콘·Info.plist를 공개 ZIP과 해시로 비교했고, 코드 서명·staple·Gatekeeper도 통과했습니다. ON 검사는 원래 사용자 상태인 OFF로 복구했고 OFF 검사는 토글하지 않았습니다. 검증 스테이지의 앱과 helper는 모두 종료했습니다.

- ON 최종 증거: `.test-artifacts/migration-upgrade-040-from-0.2.2-login-on-2026-11-10T17-31-47Z-FBAB3EBC/migration-upgrade-result.json`
- OFF 최종 증거: `.test-artifacts/migration-upgrade-040-from-0.3.0-login-off-2026-11-10T17-30-27Z-02030C29/migration-upgrade-result.json`
- 원래 실행 위치의 최종 앱도 버전 0.4.0/build 6으로 다시 실행했습니다. Dock 옵션 사용 가능, 기존 로그인 OFF 상태 유지를 확인했습니다. `.test-artifacts/final-release-040-running.json`.

공개 업데이트 검증 중 추가 `sfltool dumpbtm` 읽기가 시간 초과했습니다. 첫 ON 시도는 그 단계에서 중단했지만 원래 OFF 상태를 복구했고, 새 스테이지에서 핵심 검증 전체를 다시 수행해 통과했습니다. **이번 공개 업데이트의 BTM 저장 경로 조회는 완료했다고 주장하지 않습니다.** 로그인 ON 보존은 새 앱이 읽어 표시한 시스템 등록·승인 상태로 확인했으며, 위의 별도 고유 ID 프로브에서 확인한 BTM 경로 추적과 구분합니다. 실제 로그아웃·Mac 재시작 및 Intel Mac/macOS 13–26 실행은 확인하지 않았습니다.

## 0.3.0 폴더인바 이름과 앱 아이콘 (2026-11-11)

새 이름은 **폴더인바(Folder In Bar)**, 버전 **0.3.0 (build 5)**입니다. 앱 표시 이름·실행 파일·신규 설치 번들·메뉴 안내를 변경하고, 파란 폴더와 메뉴 막대를 결합한 아이콘을 추가했습니다. macOS AppIcon 10개 표현(16–1024px)을 빌드에 포함했습니다. 생성 원본과 프롬프트는 `docs/branding/`에 있습니다.

기존 bundle ID·서명 Team·Sparkle 키/피드·설정 키·메뉴 위치 식별자는 유지했습니다. Xcode 프로젝트/scheme/Swift 모듈은 내부 이름 `OneButton`을 유지하되 productName과 테스트 호스트·실행 scheme의 실제 앱 경로는 새 이름을 사용합니다.

- **단위 테스트 23개 통과, 실패 0개, 런타임 경고 0개**. 작업 공간에서 첫 XCTest 실행이 dyld의 라이브러리 열기 단계에 머물러 중단했습니다. 제품 소스·테스트·리소스·프로젝트 해시가 같은 `/private/tmp` 전체 복사본에서 다시 실행해 통과했습니다. 정확한 대기 원인은 단정하지 않습니다. 결과: `.test-artifacts/rename-icon-unit-local.xcresult`.
- 실제 UI에서 새 앱 metadata·안내 이름, 설정 메뉴, 폴더 연결·열기, 목록·격자 전환, 방향키, 크기 조절·재실행 복원, 전체화면 유지가 통과했습니다. 테스트 앱의 시작 완료를 기다려 명시적으로 활성화하도록 검사 스크립트를 보완했습니다. 결과: `.test-artifacts/rename-icon-ui-2.log`.
- Release Universal archive/export, 코드 서명·Release 권한·Gatekeeper, 앱과 DMG 공증·staple, Sparkle EdDSA 검증이 통과했습니다. 앱 공증 `637182fd-5797-4d32-aeb3-4db9e9628fbf`, DMG 공증 `7e35b0e5-a997-4d63-8331-2faf4987a2e5` — 모두 `Accepted`, issues 없음.
- ZIP과 DMG의 앱 실행 파일·Info.plist·AppIcon.icns가 일치하며 Applications 바로가기를 확인했습니다. 배포 로그: `.test-artifacts/release-0.3.0.log`.

```text
3e951afe4db7f27b3b13fa68ab460c0a3a37e46c20e4f07cf43a630de53b9fbe  FolderInBar-0.3.0.zip
1d6b4b51a82a9eeb77fa91d35ebd54ea66602de8498d5e3ba502130713a97c89  FolderInBar-0.3.0.dmg
```

[GitHub Release v0.3.0](https://github.com/mindw96/DesktopButton/releases/tag/v0.3.0)을 공개했습니다. 릴리스 소스 커밋은 `55f7657`입니다. ZIP·DMG·SHA256SUMS를 인증 없이 재다운로드해 로컬 최종본과 일치를 확인했고, 공개 앱의 서명·staple·Gatekeeper와 공개 DMG의 staple 검증이 통과했습니다. 공개 피드(`1fb9631`)의 build 5·0.3.0·최소 OS·ZIP URL·크기와 실제 공개 ZIP의 EdDSA 서명을 검증했습니다.

**실제 OneButton 0.2.2 → Folder In Bar 0.3.0 업데이트가 통과했습니다.** 공개 0.2.2 ZIP 해시를 확인한 격리 복사본에서 공개 피드 안내 → 다운로드 → 설치 및 재실행을 실행했습니다. 기존 `OneButton.app` 디렉터리 안에 build 5, 새 CFBundleName/DisplayName, `Contents/MacOS/Folder In Bar`, 유효한 새 AppIcon이 설치됐으며 이전 PID `97323`이 종료되고 새 PID `97368`이 실행됐습니다. 업데이트된 앱은 새 이름으로 “최신 버전”을 표시했습니다. 설치된 실행 파일·Info.plist·아이콘은 공개 ZIP과 같고 코드 서명·staple·Gatekeeper도 통과했습니다.

기존 `desktopBookmark`, `desktopLayout`, `popoverWidth`, `popoverHeight` 네 키가 모두 존재하며 업데이트 전후 값이 같은 것을 확인했습니다. 북마크 내용과 선택 폴더 경로는 로그에 남기지 않았습니다. 로그인 항목은 전후 모두 **꺼짐**으로 관찰됐으며 토글하지 않았습니다. 따라서 켜진 로그인 항목의 이름 변경 이전이나 실제 재로그인 성공을 검증했다는 의미는 아닙니다. 사용자 설치 경로를 바꾸지 않고 격리 복사본만 업데이트·종료했습니다.

첫 메뉴 자동화 시도는 등록 타이밍 때문에 항목을 찾지 못했습니다. 앱 시작 후 메뉴 등록 대기와 명시적 활성화를 거쳐 재검사했고 전체 흐름이 통과했습니다. 근거: `.test-artifacts/rename-upgrade-run-2.log`, `.test-artifacts/rename-upgrade-0.3.0-2026-11-10T16-10-49Z/rename-upgrade-result.json`. Sparkle 기본 설치 방식은 기존 설치 경로를 유지하므로 자동 업데이트 후 실제 `.app` 파일명은 `OneButton.app`으로 남을 수 있습니다. 새 DMG/ZIP의 앱은 `Folder In Bar.app`입니다.

## 0.2.2 로그인 시 자동 실행 (2026-11-11)

버전 **0.2.2 (build 4)**에 하단 설정 메뉴와 **로그인 시 자동 실행** 옵션을 추가했습니다. `SMAppService.mainApp`으로 등록·해제하고 시스템 상태를 직접 표시합니다. 승인 대기는 활성화와 구분해 안내하며, 시스템 설정으로 이동하거나 등록을 취소할 수 있습니다. 앱 시작·팝업 열기·재활성화 때 상태를 갱신합니다. 앱을 설치하거나 시작하는 것만으로 등록하지 않습니다.

- 단위 테스트 **23개 통과, 실패 0개, 런타임 경고 0개**. 등록·해제, 승인 대기 취소, 등록·해제 오류, 외부 상태 갱신, 테스트 모드의 시스템 접근 차단을 검사하는 6개 테스트를 추가했습니다. 결과: `.test-artifacts/login-item-unit.xcresult`.
- Developer ID 서명된 최종 앱의 실제 설정 메뉴에서 **미등록 → 등록·활성화 → 앱 재실행 후 활성화 유지 → 해제**를 확인했습니다. 시스템 API의 조회 결과로 표시되는 체크와 승인 대기 여부를 대조했으며 원래의 미등록 상태로 복원했습니다. 새 helper·LaunchAgent·entitlement는 추가하지 않았습니다.
- 재실행 직후 메뉴 자동화가 항목을 찾지 못한 경우에는 해당 앱을 활성화한 뒤 확인했습니다. 실제 등록·해제 결과: `.test-artifacts/login-item-release-smoke.log`, `login-item-release-verify.log`, `login-item-release-result.json`.
- 실제 Mac 재시작·로그아웃은 실행하지 않았습니다. 로그인 항목 등록과 앱 재실행을 통한 유지 확인은 실제 재로그인 검증과 구분합니다.
- Universal Release archive/export, 코드 서명과 Release 권한, 앱·DMG 공증·staple, 앱 Gatekeeper, 최종 ZIP의 Sparkle EdDSA 검증이 통과했습니다. 로그: `.test-artifacts/release-0.2.2.log`.
- 앱 공증: `f0a77852-0d91-4bed-8868-f1ae5a1daea3`, DMG 공증: `5cefc60f-c088-49a8-a35b-4c9a9ad4fbe7`. 모두 `Accepted`, issues 없음.

```text
ca4f8fc68b76249ac2c1ccbd5d16c91bd1be390e236bcc91a4ee4bd3e2ba4db4  OneButton-0.2.2.zip
a77f24a37e6cb7f61df2f809fcad331a681458117dc345cdfdfdf0f304f0e86a  OneButton-0.2.2.dmg
```

실제 UI 회귀 검사도 통과했습니다. 새 설정 메뉴와 테스트 모드의 로그인 항목 변경 차단, 폴더 선택·파일 열기, 목록·격자 전환, 키보드 이동, 팝업 크기 조절·재실행 복원, 다른 앱 전체화면 위에서 열기·크기 조절·닫기를 확인했습니다. 초기 메뉴 탐색 실패는 테스트 시작·재실행 시 테스트 앱을 활성화하도록 보완한 뒤 해결했습니다. 결과: `.test-artifacts/login-item-ui-3.log`.

[GitHub Release v0.2.2](https://github.com/mindw96/DesktopButton/releases/tag/v0.2.2)을 공개했습니다. 릴리스 소스 커밋은 `d6428c5`입니다. ZIP·DMG·SHA256SUMS를 인증 없이 다시 내려받아 로컬 최종본과 일치하는지 확인했습니다. 공개 ZIP 앱의 코드 서명·staple·Gatekeeper(`accepted / Notarized Developer ID`)와 공개 DMG의 staple도 통과했습니다. ZIP과 DMG의 앱 실행 파일·Info.plist 및 Applications 바로가기도 대조했습니다.

공개 Sparkle 피드(`7533563`)를 인증 없이 읽어 저장소 파일과 일치하는지 확인했습니다. build 4, 0.2.2, 최소 OS, 공개 ZIP URL·크기를 대조했고 공개 ZIP의 EdDSA 서명 검증이 통과했습니다. 공개 ZIP에서 꺼낸 0.2.2 앱의 **앱 업데이트 확인… → 최신 버전입니다.** 표시도 실제로 확인했습니다. 결과: `.test-artifacts/update-0.2.2-smoke.log`.

실제 재로그인·Mac 재시작, Intel Mac과 macOS 13–26의 실행은 검증하지 않았습니다. 이번 버전의 구버전 교체 설치를 반복하지 않았으며, 이전 0.2.0 → 0.2.1 교체 설치 결과는 아래 기록에 있습니다.

## 0.2.1 폴더 표시와 팝업 크기 조절 (2026-11-11)

버전 **0.2.1 (build 3)**입니다. 연결 안내를 폴더 기준으로 바꾸고, 상단에 연결된 폴더명을 표시합니다. 하단 모서리의 드래그로 팝업 폭·높이를 조절하며, 크기를 저장하고 화면 범위 안으로 제한합니다. 격자 열 수와 방향키 이동이 현재 폭을 따릅니다. 앱 업데이트 메뉴는 11pt 텍스트로 줄이고 별도 아이콘을 제거했습니다.

- 단위 테스트 **17개 통과, 실패 0개, 런타임 경고 0개**. 기존 12개에 크기 저장·복원, 최소·최대·화면 제한, 비정상 크기, 양쪽 모서리 드래그, 가변 격자 이동 검사를 추가했습니다. 결과: `.test-artifacts/folder-resize-unit.xcresult`.
- 실제 폴더 선택창 연결, 폴더명 표시, 목록·격자 전환, 방향키·Return, 폴더와 텍스트 문서 열기, 숨김 제외 및 다시 열 때 갱신을 확인했습니다.
- 실제 포인터 드래그로 폭·높이를 함께 늘리고 줄였으며, 3열에서 4열로 바뀌는 배치를 확인했습니다. 앱 재실행 후 북마크·폴더명·보기 모드·크기 복원이 통과했습니다.
- 전체화면 테스트 앱 위에서 팝업 열기, 격자 전환, 크기 조절, Esc 닫기를 실행하고 현재 전체화면 Space가 유지되는 것을 확인했습니다.
- 드래그 후 예전 크기에 남아 있던 기본 포커스 테두리는 드래그 중 포커스를 해제하고 종료 시 복구하도록 수정했습니다. 최종 캡처에서 정상 표시를 확인했습니다.
- UI 결과: `.test-artifacts/folder-resize-ui-4.log`. 테스트 임시 폴더만 사용했으며 캡처는 `docs/screenshots/`에 반영했습니다.
- 환경: Apple Silicon, macOS 27.2, Xcode 27.2, 주 화면 1920×1080 및 좌우 외부 화면이 연결된 구성. 모든 모니터·Spaces 설정 조합을 검사한 것은 아닙니다.

Release Universal archive와 Developer ID export가 통과했습니다. 앱과 DMG 공증 결과는 모두 `Accepted`, issues 없음이며 staple·validate 및 앱 Gatekeeper 검증을 통과했습니다. Sparkle 공개키 대조, 피드 metadata, 최종 ZIP의 EdDSA 검증도 통과했습니다.

- 앱 공증: `eb039ba1-e3ef-4f53-8a1a-79474f87944c`
- DMG 공증: `2abce756-d85a-4657-94bb-d5b739c9cb25`
- 최종 빌드·공증 로그: `.test-artifacts/release-0.2.1-final.log`

```text
fce0a80fdd6166e5f5173e3f2541b19891bc29ef9258f031b09d15a5bc95da9f  OneButton-0.2.1.zip
e95192885bca4b439a42c6090e0c5975c5aade0d40837780c949d5672825db00  OneButton-0.2.1.dmg
```

[GitHub Release v0.2.1](https://github.com/mindw96/DesktopButton/releases/tag/v0.2.1)을 공개했습니다. 릴리스 소스 커밋은 `77c96a8`입니다. ZIP·DMG·SHA256SUMS를 인증 없이 재다운로드하여 로컬 최종본과 byte 단위 및 SHA-256 일치를 확인했습니다. 공개 ZIP 앱의 코드 서명·staple·Gatekeeper(`accepted / Notarized Developer ID`)와 공개 DMG의 staple 검증도 통과했습니다. ZIP과 DMG의 실행 파일·Info.plist 일치 및 Applications 바로가기를 확인했습니다.

공개 Sparkle 피드(`12c9e48`)를 인증 없이 읽어 저장소 파일과 일치하는지 확인했습니다. build 3, 버전 0.2.1, 최소 OS, 공개 ZIP URL·크기를 대조하고 공개 ZIP의 EdDSA 서명을 실제 검증했습니다.

**실제 0.2.0 → 0.2.1 업데이트 설치도 통과했습니다.** 원래 공개 ZIP의 SHA-256을 대조한 뒤 별도의 `build/upgrade-0.2.1/OneButton.app` 복사본에서 수동 업데이트를 실행했습니다. 공개 피드의 0.2.1 안내 → 다운로드 → 설치 및 재실행을 거쳤고, 이전 PID `82326` 종료와 같은 앱·실행 파일 경로의 새 PID `82358`, 디스크의 `0.2.1 / build 3`을 확인했습니다. 업데이트된 앱의 실행 파일·Info.plist가 공개 ZIP과 일치하며 코드 서명·staple·Gatekeeper 검증도 통과했습니다. 새 팝업의 폴더명·크기 조절 컨트롤과 **앱 업데이트 확인… → 최신 버전입니다.** 표시를 확인했습니다.

재실행 버튼 직후 접근성 응답은 기존 프로세스 종료로 끊겼습니다. 이를 제품 실패로 판단하지 않고 별도의 검증으로 실제 교체·재실행을 확인했습니다. 근거: `.test-artifacts/upgrade-0.2.1-run.log`, `upgrade-0.2.1-verify.log`, `upgrade-0.2.1-verified.json`. 사용자 설치 경로를 덮어쓰지 않았으며 테스트 복사본만 종료했습니다.

미검증 범위: Intel Mac 및 macOS 13–26의 실제 실행, 모든 모니터·Spaces 조합, VoiceOver 음성 출력, iCloud 클라우드 전용 파일. 앱 배포 대상은 macOS 13 이상이며 Universal 바이너리를 제공합니다.

## 0.2.0 공증 및 배포 완료 (2026-11-10)

**[GitHub Release v0.2.0](https://github.com/mindw96/DesktopButton/releases/tag/v0.2.0)**를 공개했습니다. macOS 13 이상, Universal `arm64 + x86_64`, 앱 버전 `0.2.0`, build `2`입니다. 아래 11월 7일의 공증 대기 상태는 이 기록으로 갱신합니다.

| 검증 | 결과 |
| --- | --- |
| Release archive 및 Developer ID export | 통과 — Xcode 27.2 (27B52), macOS 27.2 |
| 앱 및 Sparkle framework·helper·XPC 서명 | 통과 — Team `4J7HGK26PF`, hardened runtime |
| Release 권한 | 읽기 전용 폴더·북마크·네트워크·Sparkle mach lookup, Debug 예외 없음 |
| 앱 공증 | `Accepted`, issues 없음 — `cfd458ad-87fb-47c2-aff4-46cb5ccbfb5d` |
| DMG 공증 | `Accepted`, issues 없음 — `92dcb0c0-1f05-4332-afc6-356ae15a9566` |
| 앱·DMG 공증 티켓 | staple 및 validate 통과 |
| Gatekeeper | 앱 및 공개 ZIP에서 꺼낸 앱 모두 `accepted / Notarized Developer ID` |
| 패키지 구성 | ZIP과 DMG의 앱 실행 파일 일치, DMG의 Applications 바로가기 확인 |
| 공개 파일 검증 | 인증 없는 재다운로드 성공, ZIP·DMG·SHA256SUMS가 로컬 최종본과 일치 |
| Sparkle 서명 | 앱 공개키와 Keychain 공개키 일치, 공개 ZIP의 EdDSA 실제 검증 통과 |
| 공개 업데이트 피드 | raw URL의 내용 일치, build·버전·최소 OS·URL·파일 크기 대조 통과 |
| 배포 앱의 업데이트 UI | 공개 ZIP에서 꺼낸 앱으로 수동 확인, “최신 버전입니다.” 표시 통과 |

최종 파일과 SHA-256:

```text
173edf4c2f047f15cd4e50e93a65e0aa18ab5484bdc16dd3e0a2294899c3b33c  OneButton-0.2.0.zip
6a3b6c71d9320146ed6932c5e410f2257c30cbb3294b9855ce4df45e188f84c2  OneButton-0.2.0.dmg
```

릴리스 태그 `v0.2.0`의 소스 커밋은 `222d842`, 업데이트 피드 공개 커밋은 `eca256d`입니다. 이번 작업에서는 제품 코드를 변경하지 않았으며, 기존 단위 테스트 12개와 실제 UI 검증 결과는 아래에 기록되어 있습니다. 배포 스크립트의 아키텍처 검사를 `lipo -archs` 출력 검사로 보완하고 실제 배포본에서 통과를 확인했습니다.

최종 산출물은 `dist/OneButton-0.2.0.zip`, `dist/OneButton-0.2.0.dmg`, `dist/SHA256SUMS`, `dist/appcast.xml`입니다. `dist/pending-notarization/`은 11월 7일의 미공증 초안이며 배포에 사용하지 않았습니다. 실행 로그는 `.test-artifacts/release-20261110-final.log`, Apple 공증 로그는 `.test-artifacts/notary-app-20261110.json` 및 `notary-dmg-20261110.json`, 업데이트 UI 결과는 `.test-artifacts/sparkle-release-ui-20261110.log`에 있습니다.

실제 구버전 → 신버전 교체 설치, Intel Mac 및 macOS 13–26의 실제 실행은 검증하지 않았습니다. 이번 검증은 최종 패키지·공개 다운로드·Sparkle 피드와 수동 업데이트 확인까지입니다. App Store 제출은 이번 배포 범위에 포함하지 않습니다.

## 0.2.0 추가 검증 (2026-11-07)

- 목록/격자 3열 전환, 보기 설정 저장, 48pt 파일 아이콘, 방향키 이동을 추가했습니다.
- Sparkle 2.10.1을 고정하고 자동 확인·다운로드·설치 옵션, 수동 확인, 메뉴 막대 업데이트 알림을 연결했습니다.
- 단위 테스트 **12개 통과, 실패 0개**: 기존 6개 + 격자 이동 4개 + 업데이터 비활성화/알림 상태 2개. 결과: `.test-artifacts/grid-sparkle-final-unit.xcresult`.
- Debug 임시 서명 빌드와 Release Universal 아카이브·Developer ID 내보내기가 성공했습니다.
- 실제 UI 검증에서 격자 방향키 입력이 전달되지 않는 문제를 재현했고, 격자 ScrollView의 포커스와 이동 명령 처리를 연결한 후 전체 시나리오가 통과했습니다.
- 격자 3열 배치, 방향키/Return, 아이콘 한 번 클릭, 폴더/텍스트 문서 열기, 재실행 후 북마크와 격자 설정 복원, 목록 복귀, 다른 앱의 전체 화면 위에서 격자 열기·닫기를 확인했습니다. 결과: `.test-artifacts/grid-native-ui-smoke-3.log`.
- Release 앱과 Sparkle의 framework, Installer.xpc, Updater.app, Autoupdate 서명 무결성을 확인했습니다. Developer ID, hardened runtime, arm64/x86_64를 포함합니다. 배포본에는 Debug의 library-validation 예외나 파일 쓰기 권한이 없습니다.
- ZIP·DMG 초안은 `dist/pending-notarization/`에 생성했습니다. DMG 이미지 체크섬 검증이 통과했습니다.
- 당시 공증은 `OneButtonNotary` 키체인 프로필 설정 대기 상태였으며 `appcast.xml`은 빈 피드였습니다. 11월 10일 공증 및 피드 공개를 완료했습니다.
- 공개 GitHub raw feed를 인증 없이 내려받아 저장소 파일과 일치하는지 확인했습니다. Developer ID Release 앱의 **업데이트 → 업데이트 확인…**을 실제로 눌러 Sparkle의 **최신 버전입니다.** 안내를 확인했습니다. 아직 최신 릴리스가 없는 빈 피드 확인이며, 버전 교체 설치 테스트와는 다릅니다. 결과: `.test-artifacts/sparkle-ui-smoke.log`.
- 비공개 테스트 폴더에서 현재 ZIP의 appcast 생성, 버전/URL/크기 검증, 키체인 공개키와 앱 공개키 일치, Sparkle `sign_update --verify`의 EdDSA 검증이 통과했습니다. 최종 공증 후 ZIP을 다시 만들면 반드시 서명과 검증을 다시 수행해야 합니다.
- 잘못된 다운로드 URL과 파일 크기를 넣은 피드를 `PYTHONOPTIMIZE=1`에서도 거부하는 오류 입력 검증이 통과했습니다.
- 저장소: `https://github.com/mindw96/DesktopButton`, 구현 커밋 `7c57eb3`, `main` 푸시 완료. 당시에는 공증된 릴리스와 업데이트 enclosure를 공개하지 않았습니다.

최신 공증·배포 검증 결과는 문서 상단에 기록했습니다. 아래 항목은 0.1.0 초기 구현의 검증 기록입니다.

검증일: 2026-11-07 (Asia/Seoul)

## 환경

- MacBook Pro / Apple Silicon, macOS 27.2 (26B7124)
- Xcode 27.2 (27B52), Swift 6.4.2 컴파일러 / Swift 5 언어 모드
- 앱 배포 대상 macOS 13.0, 현재 Xcode의 XCTest 실행 대상 macOS 14.0 이상
- 로컬 임시 서명, App Sandbox 활성화
- 단일 내장 디스플레이, 논리 해상도 1800 × 1169

## 빌드와 단위 테스트

| 항목 | 결과 |
| --- | --- |
| Debug 앱 빌드 및 프로세스 실행 | 통과 |
| Release 앱 빌드 | 통과 |
| Info.plist 및 entitlements 형식 | 통과 |
| 로컬 앱 코드 서명 무결성 | 통과 |
| 단위 테스트 | 6개 통과, 실패 0개 |

단위 테스트는 실제 임시 파일로 얕은 조회·숨김 제외·자연 정렬·패키지 처리를 확인하고, 없는 폴더의 실패, 미연결/빈 폴더/오류 구분, 오래된 비동기 결과 차단, 손상된 북마크, 현재 목록 밖의 열기 요청과 오류 보존을 검사합니다.

단위 테스트 결과 번들: `.test-artifacts/final-unit.xcresult`.

## 실제 UI 검증

`script/ui_smoke.swift`는 OneButton의 테스트 설정과 임시 폴더로 실제 메뉴·폴더 선택 창을 조작합니다. 메뉴 막대에서 관측한 컨트롤 위치를 사용하고, 앱 내부 화면은 해당 프로세스의 접근성 트리로 확인합니다. 화면 캡처는 OneButton 자신의 팝업 창에 한정합니다.

| 시나리오 | 결과 |
| --- | --- |
| 첫 실행 연결 안내 표시 | 통과 |
| 메뉴 열기 → Esc 닫기 → 재열기 | 통과 |
| 표준 폴더 선택 창으로 임시 폴더 접근 허용 | 통과 |
| 선택한 폴더의 파일 표시, 숨김 파일 제외 | 통과 |
| Return으로 선택한 폴더를 Finder에서 열기 | 통과 |
| 행 클릭으로 폴더를 Finder에서 열기 | 통과 |
| 텍스트 파일을 기본 앱인 TextEdit에서 열기 | 통과 |
| 팝업 한 번 클릭 재개방 시 파일 추가 반영 | 통과 |
| 앱 재실행 후 보안 범위 북마크 복원 | 통과 |
| 다른 앱의 전체 화면 위에서 팝업 열기·닫기 | 통과 |

전체 화면 검증은 별도 `OneButtonFullscreenFixture` 앱이 실제 전체 화면에 진입한 뒤 수행했습니다. 팝업이 열린 동안과 닫힌 후에 테스트 앱의 창이 현재 화면에 남아 있는지 확인했고, 열린 팝업도 실제 화면에 표시되어 있는지 Window Server 정보로 확인했습니다. 다른 앱·OS·다중 모니터 조합 전체를 검증했다는 뜻은 아닙니다.

캡처 파일: `.test-artifacts/native-first-launch.png`, `.test-artifacts/native-connected.png`, `.test-artifacts/native-fullscreen-popup.png`. 표시된 파일은 테스트 데이터입니다.

UI 실행 결과는 `.test-artifacts/native-ui-smoke.log`에 기록했습니다. 전체 흐름 통과 뒤 검증 스크립트의 진단용 로그와 추가 클릭을 제거하고 타입 검사를 했습니다. 중복 실행을 방지하는 사전 조건도 추가했습니다. 제품 코드에는 이 정리로 인한 변경이 없습니다.

### 최종 메뉴 막대 구현 선택

SwiftUI `MenuBarExtra` 시제품에서 폴더 연결 이후 닫기와 내부 표시 상태가 어긋나, 다시 열려면 아이콘을 두 번 눌러야 하는 문제를 실제 화면에서 재현했습니다. 계획의 대안대로 메뉴 막대 부분을 `NSStatusItem + NSPopover`로 전환했습니다. 표시 상태와 닫기는 `NSPopover`가 소유하며, 목록 갱신은 `popoverDidShow`에서 시작합니다. 파일 목록 UI와 파일 접근 코드는 재사용했습니다. 위 UI 결과는 전환 후 한 번 클릭으로 수행한 검증입니다.

현재 macOS의 메뉴 막대는 새 아이콘을 접힌 영역에 넣을 수 있습니다. OneButton 아이콘이 보이지 않으면 메뉴 막대의 겹화살표로 **가려진 메뉴 막대 항목 보기**를 펼쳐야 합니다. 앱에서 이 시스템 표시 설정을 강제로 바꾸지 않습니다.

## 확인하지 않은 범위

- iCloud의 클라우드 전용 파일, 오프라인 다운로드 실패, 제3자 동기화 서비스.
- macOS 13–26 실제 실행, Intel Mac, 다중 모니터 및 Spaces 설정별 조합.
- VoiceOver 음성 출력의 직접 청취. 접근성 레이블과 키보드 동작은 별도로 점검합니다.
- 실제 사용자 바탕화면 파일의 변경·삭제 테스트. 테스트는 임시 폴더만 사용합니다.
- 배포용 서명·공증, Gatekeeper 다운로드 설치, App Store 제출.

외부 앱에서 파일을 연 뒤 표시되는 Space는 대상 앱과 macOS 설정의 영향을 받습니다. 검증한 전체 화면 유지 동작은 목록을 열고 닫는 단계입니다.
