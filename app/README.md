# OLPARK RUN 앱 (Flutter · iOS/Android)

올림픽공원 러닝 추천 앱. 웹이 아니라 모바일 앱만 대상으로 한다. 화면 구성은 디자인 캔버스 "OLPARK RUN Flutter 앱"을 따른다.

- 러닝 탭: **시작** → 2·3·5km 중 하나 → 바로 달리기. 거리에 가장 가까운 공식 코스를 고르고, 짧으면 같은 코스를 더 달린다 (`course_facts.dart` planRun, 초기 설계값). 지금 날씨·대기가 위험할 때만 한 줄 경고
- 산책 탭: 언제 걸을지(아침·오후·저녁·아무 때나) 고르면 그 시간대 공원 조건 + 가장 추천하는 코스 1개 + 코스별 장단점(걷는 시간, 화장실·큰길 소음은 OSM 기준 추정, 공식 설명). 코스를 누르면 지도·경로 (`walk_screen.dart`, rankWalks)
- 러닝 중: GPS로 잰 거리(km)를 큰 숫자로, 시간·페이스·남은 거리, 옆으로 밀면 지도. 일시정지 → 끝내기 → 요약

## 실행

필요: Flutter 3.50+ (`brew install --cask flutter`), iOS는 Xcode, Android는 Android Studio(에뮬레이터)

```bash
cd backend && source .venv/bin/activate && uvicorn app.main:app --port 8000   # 백엔드 먼저
cd app
flutter pub get
flutter run                                                  # Android 에뮬레이터 (기본 주소 10.0.2.2:8000)
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8000 # iOS 시뮬레이터
```

실제 폰은 같은 Wi-Fi에서 컴퓨터 IP로 `API_BASE_URL`을 넘긴다. 백엔드를 `--host 0.0.0.0`으로 띄워야 한다.

### 실데이터 / 시연 모드

- 앱은 **실데이터가 기본**이다. 서버가 자기 `.env`의 API 키(서울시 도시데이터·에어코리아·KOPIS)로 호출하므로 앱에는 키가 없다.
- 키가 있는 팀원 서버를 쓰려면 그 서버 주소를 넘긴다 (같은 Wi-Fi, 에뮬레이터도 그대로 접속됨):
  `flutter run --dart-define=API_BASE_URL=http://<서버 IP>:8000`
- 키가 없는 서버면 실데이터가 비어서 홈에 '실시간 데이터를 가져오지 못했어요' + '시연 모드로 보기'가 뜬다. 값을 지어내지 않는다.
- 시연 모드는 설정(ⓘ)에서 켠다. DEMO 배지는 서버 응답이 샘플일 때만 붙는다.
- 앱(네이티브)은 브라우저가 아니라 백엔드 CORS 설정과 무관하다.

### 카카오맵

- `app/.env`(커밋 금지, `.gitignore`)에 `KAKAO_JS_KEY=<JavaScript 키>`와 `API_BASE_URL=...`을 넣고 `flutter run --dart-define-from-file=.env`로 실행한다.
- 카카오 디벨로퍼스 → 앱 → 플랫폼 키 → JavaScript 키 → **JavaScript SDK 도메인**에 `http://localhost:5173`이 등록돼 있어야 한다 (앱 WebView의 출처, `lib/widgets/park_map.dart`의 `_kakaoOrigin`).
- 카카오맵에서는 선택 코스의 공식 경유지 이름을 장소 검색해 번호 핀으로 표시한다. 검색 결과가 공원 경계 밖이면 제외한다.
- 핀 좌표는 검색된 장소의 대표 위치다. 검색되지 않은 경유지는 생략한다.
- 핀을 직선으로 잇지 않는다. 핀을 공식 순서대로 OSM 도보 길찾기(`routing.openstreetmap.de`, 공개 데모 서버)에 넘겨 실제 산책로를 따라가는 **추정 경로**를 그린다. 지도 아래에 추정 거리와 공식 거리를 함께 표시하고 '© OpenStreetMap'을 밝힌다. 공식 코스 선이 아니다. 계산에 실패하면 선 없이 핀만 보여준다. 보내는 값은 공원 안 장소 좌표뿐이고 사용자 위치는 보내지 않는다.
- 핀을 누르면 '카카오맵에서 걸어서 길찾기' — 카카오맵 앱(`kakaomap://route?...&by=FOOT`)이 있으면 앱, 없으면 카카오맵 웹 길찾기로 연다. 실제 걷는 길은 카카오맵이 계산한다.
- 경유지 이름이 없는 순환 코스는 `courseLoopAnchors`(park_map.dart)의 기준점을 따라 한 바퀴 그린다. 기준점은 KSPO 공식 코스 지도 그림의 선을 보고 OSM 길 위에 고른 것으로 공식 좌표가 아니다. 젊음의 길(공식 지도 그림 기준, OSM 약 4.1km / 공식 3.15km), 토성의 길(공식 그림이 아직 없어 몽촌토성 규모와 '몽촌토성 순환로' 설명 기준, OSM 약 2.5km / 공식 2.21km).
- 지도 표시: 흰 테두리 초록 경로선, 구간마다 '→ N분'(도보 추정), 번호 동그라미 + 이름표, 출발·도착은 진한 이름표. 러닝 탭 배경은 번호와 선만 흐리게 (조작 불가).
- 키가 없으면 개략도만 나온다.

## 테스트

```bash
flutter analyze
flutter test
```

## 구조

```text
lib/
  main.dart            앱 · 하단 탭(러닝/코스/기록)
  theme.dart           색·글꼴 (디자인 캔버스와 동일)
  models.dart          API 계약 타입 (값이 없으면 null, 지어내지 않음)
  api.dart             백엔드 호출은 여기서만
  app_state.dart       목표 + 추천 결과 상태
  course_route.dart    개략도 배치 (⚠ 실제 좌표 아님)
  location.dart        위치 접근 (geolocator) — 화면은 LocationSource 인터페이스만 사용
  run_tracker.dart     시간 + GPS 거리·페이스 계산
  widgets/course_map.dart, widgets/info_sheet.dart
  course_facts.dart    코스별 화장실·소음(OSM 추정), 러닝 거리→코스, 산책 순위 규칙 (초기 설계값)
  widgets/cards.dart   추천·행사·상태 카드
  screens/home_screen.dart(러닝), walk_screen.dart(산책), route_screen.dart(코스 지도), run_screen.dart(달리기·걷기 중)
```

Flutter 3.50부터 Material 위젯은 `package:material_ui/material_ui.dart`에서 가져온다 (`flutter/material.dart`는 deprecated).

## 정확성 원칙 (팀 문서 0절)

- 혼잡도는 항상 '공원 전체'로 표시. 코스별 혼잡도처럼 쓰지 않음
- 지도는 카카오 장소 검색 결과를 경유지 번호 핀으로 보여주고, 검색된 대표 위치를 공식 코스 경로로 오인하지 않게 안내
- 위치 권한이 없거나 GPS를 못 받으면 거리·페이스는 '—', 시간만 기록하고 '위치 켜기' 안내
- 데모 모드면 DEMO 배지와 '샘플 데이터' 출처를 홈에 표시
- 추천의 주의사항(영하·심야·공연 등)은 카드에 한 줄, 카드를 누르면 이유·주의사항 전부. 행사 카드를 누르면 오늘 행사 전체 목록
- 위험 조건이면 점수와 관계없이 '쉬어가요' 화면

## GPS 거리 측정

`lib/run_tracker.dart` — 초기 설계값이며 실제 러닝으로 조정 필요:

- 정확도 30m보다 나쁜 측정은 버리고 'GPS 신호가 약해요' 표시
- 직전 지점에서 초속 12m보다 빠르게 튄 점은 GPS 오류로 보고 버림
- 2m 미만 이동은 제자리 흔들림으로 보고 무시, 일시정지 중 이동도 세지 않음
- 페이스는 50m 이상 달린 뒤부터 표시
- 화면이 꺼져도 기록: Android는 포그라운드 서비스 알림, iOS는 백그라운드 위치(`UIBackgroundModes: location`, 파란 표시)
- 개략도에는 현재 위치를 찍지 않음 (코스 좌표가 없어서). 대신 코스 진행률 막대

⚠ 실제 기기에서 아직 돌려보지 않았다. 처음 실행할 때 권한 팝업·화면 끈 상태 기록·거리 정확도를 꼭 확인할 것.

## 남은 일

- [x] GPS 거리·페이스 (geolocator)
- [ ] 실제 기기에서 GPS 정확도·백그라운드 기록 확인
- [ ] 러닝 기록 저장·기록 탭
- [ ] 알림(내일 아침 추천 시간 알림)
- [x] (C) 코스 경유지 카카오 장소 검색 핀 (경로 선 좌표와 구분)
- [ ] (C) 공식 코스 경로 좌표 수집·검증 후 실제 경로 선 표시
- [ ] 배포용 https 백엔드 주소 (지금은 개발용 http 허용: Android `usesCleartextTraffic`, iOS `NSAllowsLocalNetworking`)
