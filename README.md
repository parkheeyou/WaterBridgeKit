# WaterBridgeKit

`WaterBridgeKit` 의 주요 기능
- `WaterWebView` + 기본 브릿지 처리(`water://~`)
- 크래쉬 발생시 `.log` 파일로 확인 가능
- 로그 콘솔 뷰 제공(앱에서 바로 로그 확인 가능)
- URLSession 기반 타입 안전 API 통신 모듈

## Requirements

- iOS 17 이상
- Swift 6.1 이상
- Xcode 16 이상

## Installation

GitHub 저장소를 생성한 뒤 실제 저장소 URL로 아래 값을 교체합니다.

```swift
dependencies: [
    .package(
        url: "https://github.com/<owner>/WaterBridgeKit.git",
        from: "0.1.0"
    )
]
```

사용할 타깃에는 라이브러리 제품을 연결합니다.

```swift
.product(name: "WaterBridgeKit", package: "WaterBridgeKit")
```

## Usage

```swift
import SwiftUI
import WaterBridgeKit

struct ContentView: View {
    var body: some View {
        WaterWebView(
            url: URL(string: "https://example.com")!
        )
    }
}
```

기본 WebKit 메시지 채널은 `Bridge`입니다.

```javascript
window.webkit.messageHandlers.Bridge.postMessage(message);
```

현재 제공하는 브릿지 API는 다음과 같습니다.

- `water://routeApiList` version 2
- `water://nativeInfo` version 2
- `water://exit` version 1
- `water://alert` version 1
- `water://openSafari` version 1
- `water://openWebView` version 1

## Custom channel and routes

사용 앱에서 채널 이름을 변경하고 앱 전용 브릿지를 추가할 수 있습니다.

```swift
import SwiftUI
import WaterBridgeKit

private let bridgeConfiguration = WaterBridgeConfiguration(
    channel: "BCUBridge",
    additionalRoutes: [
        WaterBridgeRoute(
            api: "appInfo",
            version: 1
        ) { message in
            let requestData = message.data as? [String: Any]

            return WaterBridgeResponse.success(
                data: [
                    "appName": "BCU",
                    "requestData": requestData ?? [:]
                ]
            ).value
        }
    ]
)

struct ContentView: View {
    var body: some View {
        WaterWebView(
            url: URL(string: "https://example.com")!,
            configuration: bridgeConfiguration
        )
    }
}
```

웹에서는 설정한 채널 이름을 사용합니다.

```javascript
window.webkit.messageHandlers.BCUBridge.postMessage(message);
```

추가 Route는 `water://routeApiList` 결과에도 자동으로 포함됩니다.
기본 Route와 동일한 API를 추가하면 앱에서 등록한 Route가 우선합니다.

## Network

네트워크 모듈은 외부 라이브러리 없이 `URLSession`과 async/await를 사용합니다.
API 목록은 `WaterAPIEndpoint`를 채택한 enum으로 별도 관리합니다.

```swift
enum AppAPI: WaterAPIEndpoint {
    case users
    case user(id: Int)
    case login

    var path: String {
        switch self {
        case .users:
            "/users"
        case let .user(id):
            "/users/\(id)"
        case .login:
            "/login"
        }
    }

    var method: WaterHTTPMethod {
        switch self {
        case .users, .user:
            .get
        case .login:
            .post
        }
    }
}
```

기본 URL과 공통 헤더를 설정해 클라이언트를 생성합니다.

```swift
let apiClient = WaterNetworkClient<AppAPI>(
    configuration: WaterNetworkConfiguration(
        baseURL: URL(string: "https://api.example.com/v1")!,
        headers: [
            "Accept": "application/json"
        ],
        headerProvider: {
            // 요청 시점마다 최신 인증 값을 반환할 수 있습니다.
            ["Authorization": "Bearer ACCESS_TOKEN"]
        }
    )
)
```

요청과 응답 모델은 `Sendable`을 함께 채택합니다.

```swift
struct LoginRequest: Encodable, Sendable {
    let email: String
    let password: String
}

struct LoginResponse: Decodable, Sendable {
    let accessToken: String
}

let result = await apiClient.request(
    .login,
    request: .json(
        LoginRequest(
            email: "water@example.com",
            password: "password"
        )
    ),
    response: LoginResponse.self
)

switch result {
case let .success(response):
    print(response.accessToken)
case let .failure(error):
    print(error.localizedDescription)
}
```

query 모델도 직접 전달할 수 있습니다.

```swift
struct UserQuery: Encodable, Sendable {
    let page: Int
    let keyword: String
}

struct User: Decodable, Sendable {
    let id: Int
    let name: String
}

let result = await apiClient.request(
    .users,
    request: .queryEncodable(
        UserQuery(page: 1, keyword: "water")
    ),
    response: [User].self
)
```

서버의 실패 응답도 별도 모델로 디코딩하려면 `errorResponse`를 지정합니다.

```swift
struct APIErrorResponse: Decodable, Sendable {
    let code: String
    let message: String
}

let result = await apiClient.request(
    .login,
    request: .json(loginRequest),
    response: LoginResponse.self,
    errorResponse: APIErrorResponse.self
)

switch result {
case let .success(response, httpResponse):
    print(response, httpResponse.statusCode)
case let .failure(failure):
    print(failure.error)
    print(failure.body?.message ?? "서버 오류")
}
```

`.plain`, `.query`, `.queryEncodable`, `.json`, `.form`, `.raw` 요청을 지원합니다.
completion 방식도 동일한 `request` 함수로 사용할 수 있으며 반환되는 `Task`를
취소하면 URLSession 요청도 함께 취소됩니다.

API 요청과 응답의 메서드, 경로, 상태 코드, 소요 시간은 DEBUG 로그 콘솔의
`API` 카테고리에 자동 기록됩니다. 요청·응답 본문 로그는 민감 정보 노출을
방지하기 위해 기본적으로 꺼져 있습니다. 필요한 개발 환경에서만
`isBodyLoggingEnabled: true`로 활성화해야 합니다.

### 파일 업로드 / 다운로드

기존 `WaterNetworkClient`의 baseURL, endpoint 메서드, 공통/동적 인증 헤더를 그대로 사용합니다.
아래 예시의 `.upload`는 POST 또는 PUT, `.download`는 GET endpoint로 정의하세요.

```swift
struct UploadResponse: Decodable, Sendable {
    let id: String
}

// 원본 파일 body 전송
let uploaded = await apiClient.upload(
    .upload,
    fileURL: localFileURL,
    contentType: "application/pdf",
    response: UploadResponse.self
)

// multipart/form-data: 여러 파일과 일반 필드
let multipart = await apiClient.upload(
    .upload,
    files: [WaterUploadFile(
        url: localFileURL,
        name: "attachment",
        fileName: "report.pdf",
        mimeType: "application/pdf"
    )],
    fields: [WaterQueryItem(name: "description", value: "보고서")],
    response: UploadResponse.self
)

// 부모 디렉터리를 미리 생성하고 사용하지 않는 파일 경로를 지정합니다.
let downloaded = await apiClient.download(
    .download,
    request: .query([WaterQueryItem(name: "id", value: "123")]),
    to: destinationURL
)
if case let .success(result) = downloaded {
    print(result.fileURL, result.statusCode)
}
```

- 업로드는 `URLSession.upload(for:fromFile:)`, 다운로드는 `URLSession.download(for:)`를 사용합니다. multipart는 64 KiB 단위로 임시 파일을 만들고 전송 후 정리합니다.
- 업로드 결과는 기존 JSON/Data/`WaterEmptyResponse` 디코딩을 사용합니다. 다운로드는 허용된 HTTP 상태 코드에서만 파일을 이동하며 기존 파일을 덮어쓰지 않습니다. 성공 결과 파일은 앱이 관리합니다.
- 다운로드 실패 시 임시 파일을 삭제합니다. HTTP 오류 본문은 최대 64 KiB로 제한됩니다.
- `synchronizer.makeTransport()`를 주입하면 파일 전송도 요청 전/응답 후 쿠키 동기화를 적용합니다.
- 호출하는 `Task`를 취소하면 전송을 취소할 수 있습니다. 현재 API는 foreground async 전송이며 진행률, 이어받기, background 전송은 제공하지 않습니다.
- 사용자 지정 `WaterNetworkTransport`는 `upload(for:fromFile:)`, `download(for:)`를 구현해야 파일 전송을 지원합니다. 기존 data-only 구현은 계속 컴파일되며 파일 전송 시 `.unsupportedTransfer`를 반환합니다.
- 파일 선택기의 security-scoped URL은 앱에서 접근 권한을 유지한 상태로 전달하거나 앱 내부 경로로 복사한 뒤 전달하세요.

## In-app debug console

`WaterWebView`는 DEBUG 빌드에서 하단 가운데에 화살표 버튼을 자동으로 표시하며, 누르면 크래시·로그 버튼이 펼쳐집니다.
버튼을 누르면 Xcode를 연결하지 않아도 현재 실행 중 발생한 로그를 앱 안에서
확인할 수 있습니다.

콘솔에서는 다음 로그를 카테고리별로 확인할 수 있습니다.

- `WEBVIEW`: 웹뷰 요청, 로딩 시작·완료 및 오류
- `BRIDGE`: 웹 브릿지 수신, 응답, 콜백 및 거절
- `CRASH`: 크래시 리포터 상태
- `EVENT`: 앱에서 직접 기록한 사용자 이벤트
- `API`: 앱에서 직접 기록한 API 요청과 응답
- `CUSTOM`: 그 밖의 앱 로그

콘솔은 최신 로그를 위에 표시하며 전체 로그 복사와 초기화를 지원합니다.
로그는 메모리에 최대 1,000개까지 저장되고 Release 빌드에서는 버튼 표시와
로그 수집이 모두 비활성화됩니다.

필요하면 특정 `WaterWebView`에서 콘솔 버튼을 끌 수 있습니다.

```swift
let configuration = WaterBridgeConfiguration(
    showsDebugConsole: false
)

WaterWebView(
    url: URL(string: "https://example.com")!,
    configuration: configuration
)
```

웹뷰가 아닌 일반 SwiftUI 화면에서도 같은 콘솔을 사용할 수 있습니다.

```swift
struct SettingsView: View {
    var body: some View {
        SettingsContent()
            .waterDebugConsole()
    }
}
```

앱 고유 이벤트와 API 통신은 `WaterDebugLogger`로 기록합니다.

```swift
WaterDebugLogger.event("로그인 버튼 선택")
WaterDebugLogger.api("POST /login request started")
WaterDebugLogger.api("POST /login -> 200")

WaterDebugLogger.log(
    "응답 디코딩 실패",
    category: .api,
    level: .error
)
```

API 요청·응답을 기록할 때에는 인증 토큰, 개인정보 등 민감한 값을 제거하거나
마스킹한 문자열을 전달해야 합니다.

## Crash reports

앱 진입점에서 크래시 수집기를 한 번 활성화합니다.

```swift
import SwiftUI
import WaterBridgeKit

@main
struct MyApp: App {
    init() {
        do {
            let result = try WaterCrashReporter.shared.start()
            if let reportURL = result.recoveredReportURL {
                print("Recovered crash report:", reportURL.path)
            }
        } catch {
            print("Crash reporter failed:", error)
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
```

크래시가 발생한 순간에는 PLCrashReporter가 안전한 원본 보고서를 기록합니다.
다음 앱 실행에서 `start()`가 이를 사람이 읽을 수 있는 `.crash.log` 파일로
변환해 Application Support의 `WaterBridgeKit/CrashReports`에 저장합니다.

```swift
let urls = try WaterCrashReporter.shared.reportURLs()
let latestURL = try WaterCrashReporter.shared.latestReportURL()
let latestText = try WaterCrashReporter.shared.latestReportText()
try WaterCrashReporter.shared.removeAllReports()
```

기본적으로 최근 10개를 보관합니다. 저장 경로와 보관 개수는 변경할 수 있습니다.

```swift
try WaterCrashReporter.shared.start(
    configuration: .init(
        directoryURL: customDirectoryURL,
        maximumReportCount: 20
    )
)
```

디버거 연결 중에는 디버깅 세션과의 충돌을 피하기 위해 수집기를 활성화하지
않습니다. 실제 수집 동작은 Xcode에서 앱을 실행한 뒤 디버거 연결을 해제하거나
릴리스 빌드에서 확인해야 합니다.

## iOS 권한 확인 및 요청

`WaterPermissionManager`는 카메라(`camera`), 마이크(`microphone`), 앱 사용 중 위치(`location`), 사진 라이브러리 읽기·쓰기(`photos`)를 지원합니다. iOS 전용 기능입니다.

```swift
import SwiftUI
import WaterBridgeKit

struct PermissionExampleView: View {
    @StateObject private var permissions = WaterPermissionManager()

    var body: some View {
        VStack {
            Button("카메라 사용") {
                Task {
                    if await permissions.ensurePermission(.camera) {
                        // 카메라 화면 표시
                    }
                }
            }
            Text(permissions.statuses[.camera]?.title ?? "확인 중")
        }
        .waterPermissionAlerts(using: permissions)
    }
}
```

- `status(for:)`: 시스템 창 없이 상태 조회. `refresh()`는 지원 권한 전체를 갱신합니다.
- `request(_:)`: 미결정 상태에서만 시스템 창을 표시하고 결과를 반환합니다. 별도 UI에서 직접 처리할 때 사용합니다. 설정 안내를 자동 표시하지 않습니다.
- `ensurePermission(_:)`: 시스템 요청 후 허용 여부를 반환하고, 미허용 시 앱 안내를 준비합니다. 같은 인스턴스를 `.waterPermissionAlerts(using:)`에 연결해야 안내가 보입니다.
- 이미 거부한 권한은 시스템 창을 다시 띄울 수 없으므로 앱 설정 이동을 안내합니다. 사용자가 취소하면 기능 진행을 중단합니다.
- `restricted`는 스크린 타임·관리 정책 안내만 표시합니다. 위치 서비스 전체가 꺼져 있으면 전역 설정 경로를 안내합니다. 설정 버튼은 공개 API로 앱 설정을 열며, 전역 위치 서비스 설정으로 직접 이동하지 않습니다.
- 사진의 `limited`는 사용 가능한 권한으로 취급합니다. 선택한 사진만 접근할 수 있으므로 전체 라이브러리 접근을 가정하면 안 됩니다.
- 설정에서 돌아오면 modifier가 상태를 갱신합니다. 권한이 허용되어도 이전 기능을 자동 실행하지 않으며 다시 버튼을 선택하면 됩니다.
- 앱이 활성화된 상태에서 요청하세요. 동일 manager의 중복 요청은 막습니다. 여러 화면에서도 하나의 manager를 공유하고 안내 modifier는 표시 중인 화면에 하나만 연결하세요.

사용 앱의 **Info.plist**에 요청할 권한의 사용 목적을 추가해야 합니다. 패키지 자체에 설정해도 사용 앱에는 적용되지 않습니다.

| 권한 | Info.plist 키 |
| --- | --- |
| 카메라 | `NSCameraUsageDescription` |
| 마이크 | `NSMicrophoneUsageDescription` |
| 앱 사용 중 위치 | `NSLocationWhenInUseUsageDescription` |
| 사진 읽기·쓰기 | `NSPhotoLibraryUsageDescription` |

미결정 상태에서 사용 목적이 없거나 비어 있으면 시스템 요청 전에 오류를 반환하여 설정 누락으로 인한 종료를 방지합니다. 백그라운드 위치·알림·블루투스 권한과 웹뷰의 웹 콘텐츠 권한 위임은 이 API에 포함하지 않습니다.

## 앱·웹 쿠키 세션 동기화

`WaterSessionSynchronizer`는 WebKit의 `WKHTTPCookieStore`와 전용 `URLSession` 쿠키 저장소를 연결합니다. 하나의 로그인 서비스에는 하나의 인스턴스를 유지하고, 웹뷰와 앱 API 클라이언트에 **같은 인스턴스**를 연결하세요.

```swift
import SwiftUI
import WaterBridgeKit

@MainActor
final class AppSession {
    let synchronizer: WaterSessionSynchronizer
    let apiClient: WaterNetworkClient<AppAPI>

    init() throws {
        synchronizer = try WaterSessionSynchronizer(
            allowedDomains: ["example.com"],
            cookieNames: ["SESSIONID", "XSRF-TOKEN"]
        )
        apiClient = WaterNetworkClient<AppAPI>(
            configuration: .init(baseURL: URL(string: "https://example.com/api")!),
            transport: synchronizer.makeTransport()
        )
    }
}

// 웹뷰를 만들 때 기존 앱·웹 쿠키 동기화가 완료된 후 첫 URL을 로드합니다.
WaterWebView(
    url: URL(string: "https://example.com/login")!,
    configuration: .init(sessionSynchronizer: appSession.synchronizer)
)
```

`AppAPI`는 Network 섹션처럼 `WaterAPIEndpoint`를 채택한 앱의 endpoint enum입니다. `AppSession`은 앱 수준에서 소유하세요. 일반 `URLSession.shared`를 사용하는 기존 클라이언트는 자동으로 연결되지 않습니다.

### 로그인 흐름

- **앱 로그인:** 위 `apiClient`로 로그인 API 호출 → URLSession이 응답의 `Set-Cookie`를 저장 → transport가 웹 저장소에 반영한 뒤 응답 반환 → 같은 세션으로 웹뷰 사용.
- **웹 로그인:** 서버가 웹뷰에 `Set-Cookie` 전달 → 쿠키 변경 observer가 앱 저장소에 반영 → 다음 앱 API 요청 직전에도 동기화 장벽을 수행.
- 브릿지로 웹 로그인 완료 알림을 받은 직후에는 `await synchronizer.synchronizeFromWeb()`를 호출한 뒤 로그인 확인 API를 요청할 수 있습니다. JavaScript에서 세션 쿠키 값을 읽거나 네이티브에 직접 전달할 필요가 없습니다.
- 다른 네트워크 라이브러리로 로그인했다면 그 구현이 저장한 **실제 HTTPCookie**를 `try await synchronizer.setCookiesFromNative(cookies)`로 설치하세요. 요청 전 동기화 및 응답/리다이렉트에서 쿠키 저장은 해당 구현에서 처리해야 합니다.
- `await synchronizer.start()`로 웹뷰가 없어도 관찰과 초기 동기화를 시작합니다. 웹뷰에 연결하거나 transport를 사용하면 자동 시작합니다. `stopObserving()`는 자동 관찰을 중단하며 다음 start/요청/명시적 동기화에서 다시 시작합니다.

### 공유 범위와 쿠키 속성

`allowedDomains`와 `cookieNames`는 필수이며 서버의 실제 설정에 맞춰 지정합니다. `example.com`은 해당 도메인과 `api.example.com` 같은 하위 도메인의 지정된 이름 쿠키를 허용합니다. `example.com.evil.test` 같은 유사 도메인은 허용하지 않습니다. 쿠키의 원래 Domain/Path/Secure/HttpOnly/만료 속성을 유지하며, 같은 이름이라도 도메인·경로가 다르면 별도 쿠키로 처리합니다.

도메인 허용 목록은 쿠키의 Domain을 확장하는 기능이 아닙니다. 웹의 host-only 쿠키가 `www.example.com`에 설정돼 있으면 `api.example.com`으로 전송할 수 없습니다. 양쪽 호스트에서 같은 쿠키를 쓰려면 서버가 적절한 Domain을 설정하거나 공통 인증 서버로 세션을 교환해야 합니다. 서버가 CSRF 쿠키·헤더를 요구하면 쿠키 이름을 함께 등록하고 요청 헤더도 서버 규약에 맞게 설정하세요. Cookie 헤더는 직접 덮어쓰지 말고 URLSession이 URL에 맞춰 생성하도록 두세요.

HttpOnly 쿠키는 JavaScript로 주입하지 않고 네이티브 저장소 API로 공유합니다. 세션 쿠키 값은 동기화 모듈의 로그에 기록하지 않으며 `cookieCounts()`는 개수만 제공합니다. 개수가 1 이상이어도 인증 성공을 뜻하지 않으므로 서버의 세션 확인 API로 유효성을 판단하세요.

기본 WebKit 저장소는 `.default()`입니다. 네이티브 저장소는 인스턴스 전용 메모리 저장소이며 다음 앱 실행 시 웹 저장소에 남아 있는 범위 내 쿠키를 가져옵니다. 재실행 후 유지 여부는 쿠키 만료 및 WebKit 정책에 따릅니다. 메모리 전용 양쪽 저장소가 필요하면 `websiteDataStore: .nonPersistent()`를 전달하세요. 앱에서 이미 저장한 초기 쿠키를 복원할 때는 `initialCookies:`를 전달할 수 있습니다.

### 충돌과 로그아웃

변경된 쪽의 쿠키를 반영하고 삭제도 전파합니다. 양쪽이 같은 쿠키를 동시에 변경하면 `synchronizeFromWeb()`는 웹을, `synchronizeFromNative()`는 앱을 우선합니다. 초기 동기화의 충돌 정책은 기본 `.preferWeb`이며 `initialConflictPolicy: .preferNative`로 바꿀 수 있습니다. 저장소 간 원자적 트랜잭션은 아니므로 서로 다른 계정으로 앱·웹 로그인을 동시에 실행하지 마세요.

```swift
// 서버 로그아웃 성공 이후 수행합니다.
// 진행 중인 웹 로그인/요청도 앱에서 중단하고 로그인 화면으로 전환하세요.
await appSession.synchronizer.clearSession()
```

`clearSession()`은 지정한 도메인·이름의 쿠키만 양쪽에서 삭제합니다. 다른 쿠키, 캐시, localStorage는 삭제하지 않습니다. 진행 중인 관리 대상 네이티브 요청을 취소하고 네이티브 저장소를 교체하므로 이전 응답이 새 세션으로 반영되지 않습니다. 이 API 자체는 서버 세션을 폐기하지 않습니다. 서버 로그아웃 호출과 웹의 진행 중인 요청 정리는 앱이 담당합니다.

이 기능은 쿠키 기반입니다. Bearer 토큰·localStorage 토큰·다른 서비스 간 SSO는 별도 인증 연결이 필요하며 현재 기능에 포함하지 않습니다.

관련 API: [Apple WKHTTPCookieStore](https://developer.apple.com/documentation/webkit/wkhttpcookiestore), [URLSessionConfiguration.httpCookieStorage](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/httpcookiestorage).


## 앱 종료 브릿지 (iOS)

`WaterWebView`에서 `water://exit`를 호출하면 **앱을 종료하겠습니까?** 확인 창이 표시됩니다. **취소**는 앱을 유지하고, **종료**를 선택한 경우에만 프로세스를 종료합니다. 표시 중인 확인 창이 있으면 중복 요청으로 창을 추가하지 않습니다.

```javascript
const response = await window.webkit.messageHandlers.Bridge.postMessage({
  api: "water://exit"
});
// response.status.code === "0000"
// response.data.confirmationRequired === true
```

기존 water 스킴 호출(`location.href = "water://exit"`)도 지원합니다. 응답은 **종료 확인 요청이 접수되었다는 뜻**이며 사용자가 종료에 동의했다는 결과가 아닙니다. 커스텀 채널을 설정했다면 해당 채널 이름을 사용하세요. `routeApiList`에도 자동 포함됩니다. 앱에서 같은 API의 추가 Route를 등록하면 기존 규칙대로 앱 Route가 우선하며 기본 종료 확인 창은 표시하지 않습니다.

iOS에는 정상 종료용 공개 API가 없어 확인 시 `Darwin.exit(EXIT_SUCCESS)`를 호출합니다. Apple은 이 방식이 강제 종료처럼 보이고 `applicationWillTerminate` 등의 종료 콜백이 호출되지 않아 데이터 저장이 생략될 수 있다고 안내합니다. 배포 앱에서 사용할 때는 이 제약을 고려하고 필요한 데이터는 종료 확인 전에 저장하세요. [Apple QA1561](https://developer.apple.com/library/archive/qa/qa1561/_index.html)


## 외부 브라우저 및 앱 내부 웹뷰 열기 (iOS)

다음 두 브릿지는 HTTP/HTTPS URL을 받아 이동합니다.

```javascript
const url = "https://example.com/page?q=one&next=two#detail";

// 외부 브라우저/URL 처리 앱으로 전달
await window.webkit.messageHandlers.Bridge.postMessage(
  "water://openSafari?url=" + encodeURIComponent(url)
);

// 앱 안에 닫기 버튼이 있는 새 웹뷰 화면 표시
await window.webkit.messageHandlers.Bridge.postMessage(
  "water://openWebView?url=" + encodeURIComponent(url)
);

// JSON data.url 형식도 지원 (이 형식에서는 URL을 별도로 인코딩하지 않습니다.)
await window.webkit.messageHandlers.Bridge.postMessage({
  api: "water://openWebView",
  data: {url: "https://example.com/page"}
});

// water 스킴 이동 방식도 동일합니다. 이 방식에는 Promise 응답이 없습니다.
// location.href = "water://openWebView?url=" + encodeURIComponent(url);
```

URI의 `url` 값에는 전체 목적 URL을 `encodeURIComponent`로 한 번 인코딩하세요. 라이브러리는 쿼리를 한 번만 디코딩하므로 대상 URL의 기존 퍼센트 인코딩·쿼리·fragment가 보존됩니다. JSON의 기존 `payload.url` 및 `params.url`도 지원합니다. URL 누락, 중복 url 쿼리, 서로 다른 data/query URL, 사용자 정보가 포함된 주소, 상대 주소, HTTP/HTTPS 이외의 스킴은 실패 응답(`9999`)으로 거절합니다.

성공 응답은 `status.code: "0000"`, `data: {requested: true, target: "safari" | "webView"}`이며 **열기 요청 접수**를 뜻합니다. 외부 앱 실행이나 웹페이지 로딩 완료를 보장하지 않습니다. 외부 열기 실패 및 웹 로딩 오류는 앱 화면에서 안내합니다.

`openSafari`는 Safari를 강제 지정하지 않고 `UIApplication.open`으로 iOS의 기본 브라우저/연결된 URL 처리 앱에 전달합니다. Universal Link 설정에 따라 연결된 앱이 열릴 수도 있습니다. 외부 브라우저의 로그인 쿠키는 앱의 WebKit 저장소와 공유하지 않습니다.

`openWebView`는 현재 화면 위에 모달 웹뷰를 표시합니다. 닫으면 기존 페이지로 돌아오며, 새 웹뷰에도 기존 채널·추가 Route·디버그 콘솔·세션 동기화 설정을 전달합니다. 이미 웹뷰를 표시하거나 외부 열기를 처리 중이면 같은 화면의 추가 요청은 실패 응답으로 처리합니다. 앱 전용 추가 Route로 같은 API를 등록하면 기본 동작 대신 해당 Route가 실행됩니다.

[Apple UIApplication.open](https://developer.apple.com/documentation/uikit/uiapplication/open(_:options:completionhandler:))


## 메시지 알림 브릿지 (iOS)

`water://alert`에 `message`를 전달하면 `WaterWebView`가 제목 **알림**, 전달받은 메시지 본문, **확인** 버튼으로 구성된 네이티브 알림을 표시합니다. 메시지는 HTML이 아닌 일반 텍스트로 표시합니다.

```javascript
await window.webkit.messageHandlers.Bridge.postMessage({
  api: "water://alert",
  data: {message: "처리가 완료되었습니다."}
});

// URI 방식: message 값을 한 번 인코딩합니다.
const message = "처리가 완료되었습니다. 다시 확인해 주세요.";
await window.webkit.messageHandlers.Bridge.postMessage(
  "water://alert?message=" + encodeURIComponent(message)
);
// location.href = "water://alert?message=" + encodeURIComponent(message);
```

기존 `payload.message` 및 `params.message`도 지원합니다. 커스텀 채널을 설정했다면 해당 채널 이름을 사용하세요. 메시지 누락·빈 문자열·문자열이 아닌 값·중복 쿼리·서로 다른 data/query 메시지는 `9999` 실패 응답을 반환합니다.

성공 응답은 `status.code: "0000"`, `data: {requested: true}`로 **알림 표시 요청 접수**를 뜻하며 사용자가 확인 버튼을 누른 결과는 아닙니다. 이미 메시지 알림이 표시 중이면 기존 메시지를 유지하고 새 요청은 실패 응답을 반환합니다. 확인 후에는 다음 요청을 받을 수 있습니다. `routeApiList`에도 자동 포함되며 앱 전용 Route로 `water://alert`를 등록하면 기본 알림 대신 앱 Route가 실행됩니다.

## ViewController 조회 및 전체 닫기 (iOS)

`WaterViewControllerManager`는 `@MainActor`에서 UIKit 화면을 조회하고 정리합니다.

```swift
// 활성 key window가 하나이면 자동 선택합니다.
let current = WaterViewControllerManager.currentViewController()
let top = WaterViewControllerManager.topViewController()
let root = WaterViewControllerManager.rootViewController()

// ViewController 안에서는 자신의 창을 명시하는 것을 권장합니다.
if let window = view.window {
    let top = WaterViewControllerManager.topViewController(in: window)
    try await WaterViewControllerManager.dismissAll(in: window, animated: true)
}

// scene을 알고 있는 경우
if let window = WaterViewControllerManager.activeWindow(in: windowScene) {
    let current = WaterViewControllerManager.currentViewController(in: window)
}
```

- `currentViewController`: 루트에서 선택된 탭과 navigation의 마지막 화면을 따라갑니다. 모달은 제외합니다.
- `topViewController`: 위 기준에 더해 `presentedViewController`를 따라 모달·알럿까지 포함합니다.
- `rootViewController`: 컨테이너를 해석하지 않고 해당 창의 루트를 반환합니다.
- `currentViewController(from:)` / `topViewController(from:)`: 창 대신 시작 ViewController를 직접 전달할 수 있습니다.

Navigation과 Tab, Split View 컨테이너를 지원합니다. Split View는 마지막(detail) 열을 기준으로 조회합니다. 커스텀 컨테이너는 선택된 child를 추측하지 않고 컨테이너 자신을 반환하므로 앱에서 적절한 child를 `from:`에 전달하세요.

`dismissAll`은 **대상 창의 루트를 유지**하고 그 아래의 모든 모달을 닫습니다. 이후 루트에 연결된 표준 UIKit Navigation/Tab/Split 컨테이너의 navigation 스택을 루트로 되돌립니다. 비선택 탭의 navigation도 정리하지만 선택한 탭과 다른 창은 유지합니다. `animated`는 모달 닫기에 적용하고 navigation 스택은 애니메이션 없이 정리합니다. 완료를 `await`한 뒤 다음 화면을 표시하세요. 커스텀 컨테이너와 SwiftUI 내부 navigation 스택은 임의로 변경하지 않습니다.

여러 foreground scene에 key window가 존재하면 자동으로 하나를 고르지 않습니다. 자동 조회는 `nil`, 전체 닫기는 `noTargetWindow` 오류를 반환하므로 `in:`으로 창을 명시하세요. 루트 없음, 화면 전환 진행 중, 같은 창의 중복 닫기도 오류로 반환합니다. 닫기 중 앱이 루트를 교체하면 새 루트를 건드리지 않고 `rootViewControllerChanged`를 반환합니다.

이 기능은 UIKit ViewController용 네이티브 API이며 새 웹 브릿지를 등록하지 않습니다. SwiftUI `NavigationStack`의 `path`, `.sheet`/`.fullScreenCover`의 binding은 앱의 상태 모델에서 별도로 초기화해야 합니다. UIKit에서 SwiftUI가 관리하는 presentation을 직접 닫는 것만으로 SwiftUI 상태까지 초기화된다고 가정하지 마세요.

[Apple 모달 닫기](https://developer.apple.com/documentation/uikit/uiviewcontroller/dismiss(animated:completion:)), [UINavigationController.topViewController](https://developer.apple.com/documentation/uikit/uinavigationcontroller/topviewcontroller)

## 파일 경로

```swift
// 앱 데이터 샌드박스 루트 (Documents, Library, tmp의 부모)
let root = WaterFilePath.rootFolderPath()

// 앱 전용 Documents/Downloads. 없으면 생성하며 생성 실패 시 throw합니다.
let downloads = try WaterFilePath.getDownloadPath()
let destination = URL(fileURLWithPath: downloads, isDirectory: true)
    .appendingPathComponent("report.pdf")
// await apiClient.download(.download, to: destination)

// 호스트 앱 번들 리소스의 www 폴더. 없으면 throw합니다.
let www = try WaterFilePath.getFullResourceWWWRootPath()
// 다른 리소스 번들이면 bundle: 인자로 지정합니다.
```

반환값은 `file://` URL 문자열이 아닌 절대 파일 시스템 경로입니다. 다운로드 폴더는 시스템 공용 Downloads와 별개이며, www는 읽기 전용 번들 리소스입니다. Xcode에 www 디렉터리 구조가 유지되도록 리소스로 포함해야 합니다. `Resources/www`처럼 리소스를 평탄화하여 파일만 복사하면 www 폴더를 찾을 수 없습니다. 빌드된 앱 번들에 실제 `www/` 디렉터리가 있는지 확인하세요.

앱 컨테이너 경로는 설치·업데이트 과정에서 바뀔 수 있으므로 전체 경로를 영구 저장하지 말고 사용할 때 다시 조회하세요.

## 브릿지 스킴 변경

기본 스킴은 `water`이며 앱별로 변경할 수 있습니다. WebKit 메시지 핸들러 이름인 `channel`과 URL 스킴인 `scheme`은 별개입니다.

```swift
let configuration = WaterBridgeConfiguration(
    channel: "Bridge",
    scheme: "myapp",
    additionalRoutes: [
        WaterBridgeRoute(api: "custom", version: 1) { message in
            WaterBridgeResponse.success(data: ["handled": true]).value
        }
    ]
)
// 이 configuration을 WaterWebView의 configuration 인자에 전달합니다.
```

```javascript
window.webkit.messageHandlers.Bridge.postMessage("myapp://alert?message=hello");
window.webkit.messageHandlers.Bridge.postMessage({
  api: "myapp://openWebView",
  data: { url: "https://example.com" }
});
// URL 탐색 방식도 동일한 스킴을 사용합니다.
location.href = "myapp://exit";
```

기본 브릿지와 `routeApiList`의 API 주소도 설정한 스킴으로 변경됩니다. 앱 전용 Route는 `WaterBridgeRoute(api: "custom", version: 1)`처럼 API 이름만 등록하세요. Route는 스킴과 독립적으로 재사용되며, 동일한 이름의 기본 브릿지를 재정의할 수 있습니다. 기존 전체 URI 등록은 호환을 위해 스킴을 제거하고 API 이름으로 저장합니다. `route.api`와 `route.descriptor.api`는 API 이름이며, `routeApiList` 응답에는 현재 스킴을 조합한 전체 주소를 반환합니다. 스킴 없는 `api: "alert"`는 현재 설정한 스킴을 붙입니다. 명시적으로 다른 스킴을 사용한 주소는 현재 스킴으로 바꾸지 않습니다. `channel`과 `scheme`은 WebView를 생성할 때 결정되므로 변경하려면 WebView를 새로 생성하세요.

스킴은 영문자로 시작하고 영문자·숫자·`+`·`-`·`.`을 사용할 수 있으며 소문자로 정규화합니다. 빈 값, 잘못된 문법, `http`·`https`·`file`·`javascript`·`data`·`about`은 프로그래밍 오류로 처리합니다. WebView 내부에서 가로채므로 이 용도만을 위해 앱의 Info.plist URL Types에 등록할 필요는 없습니다.

웹 코드도 스킴 변경과 무관하게 재사용하려면, `postMessage`에서 API 이름만 전달하세요. 네이티브가 현재 WebView의 스킴을 붙여 처리합니다. 예제 `bridge-demo.html`도 이 방식을 사용합니다.

```javascript
const handler = window.webkit.messageHandlers.Bridge;
await handler.postMessage({ api: "routeApiList" });
await handler.postMessage({ api: "alert", data: { message: "hello" } });
await handler.postMessage({ api: "openWebView", data: { url: "https://example.com" } });
```

명시적인 URI 호출(`water://...`, `test://...`)과 `location.href` 탐색 방식은 앱에 등록된 스킴과 일치해야 합니다. 예를 들어 앱이 `test`를 사용하면 `water://alert`는 지원하지 않는 API입니다.


### 크래시 보고서 플로팅 버튼

DEBUG 빌드의 `.waterDebugConsole()`은 하단 가운데에 원형 배경 없는 작은 이중 위쪽 화살표 버튼을 표시합니다. 화살표를 누르면 `크래시`와 `로그` 버튼이 펼쳐지고, 이중 아래쪽 화살표로 다시 접을 수 있습니다. 크래시 보고서 또는 로그를 열면 메뉴가 접히며, 화면을 닫은 뒤에는 화살표만 표시됩니다. `WaterWebView`에는 기본 적용되어 있으므로 웹뷰에서도 저장된 크래시 보고서를 열 수 있습니다. `크래시` 버튼은 `WaterCrashReportsView`를 시트로 표시하며 목록, 상세 내용, 공유, 삭제 기능을 제공합니다. 로그 콘솔을 열면 플로팅 버튼은 숨겨지고 닫으면 다시 표시됩니다. Release 빌드에는 플로팅 버튼이 표시되지 않습니다.

앱에서 별도 버튼으로도 같은 화면을 사용할 수 있습니다.

```swift
.sheet(isPresented: $showsCrashReports) {
    WaterCrashReportsView()
}
```

## 웹페이지의 전화 / 문자 링크

`WaterWebView`는 메인 프레임에서 발생한 `tel:`·`sms:` URL 탐색을 가로채고 시스템 URL 열기로 전달합니다. 브릿지 등록이나 `postMessage` 호출은 필요하지 않으며, 앱에 설정된 브릿지 스킴과도 무관합니다.

```html
<a href="tel:01012345678">전화하기</a>
<a href="sms:01012345678">문자 보내기</a>
<a href="sms:01012345678" target="_blank">새 창 링크로 문자 보내기</a>
```

번호를 포함한 URL을 그대로 전달하며, 전화 연결 확인 및 문자 작성·전송은 시스템 앱에서 진행합니다. `sms:`만 전달하면 수신자를 지정하지 않은 문자 작성 화면을 요청할 수 있습니다. 관련 동작은 [Apple 전화 링크 문서](https://developer.apple.com/library/archive/featuredarticles/iPhoneURLScheme_Reference/PhoneLinks/PhoneLinks.html)와 [문자 링크 문서](https://developer.apple.com/library/archive/featuredarticles/iPhoneURLScheme_Reference/SMSLinks/SMSLinks.html)를 따릅니다.

해당 스킴의 웹뷰 탐색은 취소되므로 전화·문자 링크가 웹페이지 로딩 오류 화면으로 바뀌지 않습니다. 시스템에서 URL을 열 수 없다고 반환하면 안내 알림을 표시합니다. 시뮬레이터나 해당 기능을 지원하지 않는 기기에서는 열리지 않을 수 있으므로 실제 iPhone에서도 확인하세요. 하위 프레임의 시스템 앱 호출과 처리 중 중복 요청은 차단하며, HTTP/HTTPS 탐색과 기존 브릿지 처리는 유지합니다. `canOpenURL` 사전 조회를 사용하지 않으므로 이 기능을 위한 `LSApplicationQueriesSchemes` 추가는 필요하지 않습니다.

## 웹 console 로그 수집

DEBUG 빌드에서는 `WaterWebView`가 문서 시작 시 JavaScript를 주입하여 `console.log/info/debug/warn/error`를 네이티브 로그로 전달합니다. 하단 **로그 → WEBVIEW**에서 `[console.log][main] ...` 형식으로 확인하거나 Xcode 콘솔에서 볼 수 있습니다. iframe의 출력은 `[iframe]`으로 표시됩니다. 원래 console 함수도 호출하므로 Safari 개발자 도구의 출력은 유지됩니다.

객체·배열, Error 스택, 처리되지 않은 JavaScript 오류 및 Promise rejection을 기록합니다. 순환 참조·getter·깊은 객체를 안전하게 요약하며 한 번에 최대 20개 인자, 문자열당 2,000자, 메시지당 12,000자로 제한합니다. WebKit의 파일/출처 보안 정책으로 오류 상세가 `Script error.`로 가려지면 해당 메시지만 기록할 수 있습니다. 네트워크 요청 자체나 개발자 도구 전체 기능을 수집하는 것은 아닙니다.

```swift
// DEBUG 빌드에서 기본 활성화. 화면 표시 여부와 수집 여부는 독립 설정입니다.
WaterBridgeConfiguration(capturesWebConsoleLogs: false) // 웹 로그 수집 해제
```

Release 빌드에는 수집 스크립트와 전용 메시지 핸들러를 설치하지 않습니다. 브릿지 채널/스킴과는 독립적으로 동작하며 WebView를 해제할 때 로그 핸들러도 제거합니다. 이 설정은 WebView 생성 시 적용됩니다. 예제 `bridge-demo.html`의 웹 console 로그 버튼으로 동작을 확인할 수 있습니다.

### 긴 로그 자동 요약

앱 내 디버그 콘솔의 공통 저장소는 한 메시지의 본문이 기본 4,000자를 초과하면 **앞 3,000자 + 생략 안내 + 뒤 1,000자**로 요약합니다. base64가 포함된 body도 로그 항목은 유지하며 전체 길이와 생략한 글자 수를 표시합니다. 한글·이모지는 글자 경계를 유지합니다. `WaterDebugLogger.log`의 시스템 로그 출력도 같은 기준을 적용합니다.

화면의 복사/내보내기에도 요약된 메시지가 사용되며 원본 전체를 메모리에 보관하지 않습니다. 이 처리는 `WaterDebugLogCenter.record`를 거치는 로그에 적용됩니다. 외부 logger의 출력을 자동으로 수집하는 기능은 아닙니다. 별도 저장소를 직접 생성하는 경우 `WaterDebugLogCenter(maximumMessageLength: 8_000)`처럼 조정할 수 있습니다. 기본 앱 내 콘솔은 공유 저장소의 4,000자 제한을 사용합니다.
