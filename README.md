# PlaceHold — 위치 기반 앱 사용 제한 (기술 검증 프로토타입, Android)

등록한 장소(지오펜스)에 들어가면 선택한 앱이 열릴 때 차단 화면을 띄운다.
UI는 Figma "Page 2" 디자인(01~07)을 기준으로 만들었다.

- 대상: Android 7.0(API 24) ~ Android 17(API 37), `targetSdk = 37`
- 검증: Android 17(API 37) 에뮬레이터에서 권한 흐름, 장소 추가, 차단, 일시 해제, 이탈을 확인했다

## 구조

| 위치 | 역할 |
|---|---|
| `android/.../VersionPolicy.kt` | **버전 분기를 한 곳에 모은 파일** |
| `android/.../Permissions.kt` | 권한 상태 조회와 버전별 요청 흐름 |
| `android/.../GeofenceManager.kt`, `GeofenceReceiver.kt` | Play 서비스 지오펜싱, 현재 위치 확인, 재부팅 후 재등록 |
| `android/.../BlockAccessibilityService.kt` | 포그라운드 앱 감지 → 차단 화면(`BlockActivity`) 실행 |
| `android/.../Store.kt` | 장소·상태·통계 저장(SharedPreferences). Flutter 엔진 없이도 동작 |
| `android/.../NativeBridge.kt` | Flutter ↔ 네이티브 MethodChannel `placehold/native` |
| `lib/screens/*` | 홈(01·02), 장소(03), 장소 설정(04), 설정(05), 차단(06), 장소 추가(07), 권한 설정 |

## 버전별 분기

| 버전 | 분기 내용 |
|---|---|
| API 24~28 | 백그라운드 위치 권한 없음 → 위치 권한만으로 동작 |
| API 29 | 정확한 위치 + 백그라운드를 한 다이얼로그에서 요청 |
| API 30+ | 백그라운드 위치는 별도 요청 → 시스템 설정 화면. 무시되면 앱 정보로 안내. `<queries>`로 런처 앱만 조회 |
| API 31+ | "대략적 위치" 감지 후 정확한 위치 재요청. 지오펜스 PendingIntent `FLAG_MUTABLE` |
| API 33+ | 알림 런타임 권한. 접근성 "제한된 설정" 안내. Geocoder 비동기 API. `queryIntentActivities` 새 오버로드 |
| API 35+ | edge-to-edge 강제 → 모든 버전에서 edge-to-edge + SafeArea로 통일 |

## 빌드에 필요한 것

저장소에는 키와 Firebase 설정 파일을 넣지 않았다.

1. **Kakao 키**: Kakao Developers에서 REST API 키와 JavaScript 키를 발급하고, JavaScript 키의 플랫폼(Web)에 `https://localhost`를 등록한다. 빌드할 때 넘긴다.
   ```bash
   flutter run --dart-define=KAKAO_REST_KEY=<REST 키> --dart-define=KAKAO_JS_KEY=<JavaScript 키>
   ```
2. **Firebase**: 패키지 이름 `kr.ac.handong.placehold`로 Android 앱을 등록하고 받은 `google-services.json`을 `android/app/`에 넣는다. Authentication에서 Google·이메일 로그인을 켜고, Firestore에 [firestore.rules](firestore.rules)를 게시한다. Google 로그인에는 서명 키의 SHA-1 등록이 필요하다.

## 주요 기능

- 장소 진입 시 고른 앱 차단, 일시 해제, 장소 안에서만 뜨는 고정 알림
- 집중 기록: 최근 5주 잔디(일~토)와 주간 막대그래프(fl_chart)
- 로그인(Google·이메일, 게스트 가능)과 Firestore 백업, 한 계정 한 기기
- 친구: 친구 코드로 요청·수락, 서로의 날짜별 집중 시간 보기 (`lib/friends.dart`)
- 홈 화면 위젯: 오늘 집중 시간과 5주 잔디 (`FocusWidget.kt`)

## 테스트 방법

1. Android Studio 또는 `flutter run`으로 설치한다. APK 파일로 직접 설치하면 Android 13+에서 접근성 서비스가 "제한된 설정"으로 막힌다.
2. 첫 실행 때 나오는 권한 화면에서 1~3단계를 완료한다.
3. 장소 탭 → + → 현재 위치(또는 주소 검색)로 장소를 추가하고 차단할 앱을 고른다.
4. 실제로 이동하지 않고 시험하려면 에뮬레이터에서 `adb emu geo fix <경도> <위도>`로 위치를 바꾼 뒤 홈의 위치 칩을 누른다.
5. 차단할 앱을 열면 차단 화면이 뜬다.

### 알려진 제약

- **지오펜스 오류 1000**: 기기의 "Google 위치 정확도"가 꺼져 있으면 백그라운드 지오펜스를 등록할 수 없다. 에뮬레이터는 기본으로 꺼져 있다. 이때도 앱을 열 때마다 현재 위치를 직접 확인해 진입·이탈을 보정한다.
- **재설치 후 접근성 서비스 재연결**: 개발 중 재설치하면 접근성 서비스가 "Binding" 상태에 머물 수 있다. 접근성 설정에서 껐다 켜면 해결된다.
- 디자인의 "Face ID" 옵션은 넣지 않았다.
