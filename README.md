# Game Foundation

Godot 4.7.2의 공통 UI와 동작 계약 원본, 이를 실행하는 소프트 어드벤처 레퍼런스다. 코드 MIT, 직접 만든 예제 그림 CC0, 글꼴 OFL이다.

```sh
npm start
npm test
python3 tools/check.py --capture --size 320x568 --out build/review-320
```

Python 3.11 이상과 Godot이 설치돼 있으면 npm 의존성 설치, 네트워크와 개인 스킬 없이 실행한다. `npm test`는 실제 입력, 저장과 복원, 지원코드, 분석, 결제 상태와 순위 계약을 확인한다. 검증은 추적 소스를 바꾸지 않는다. 로컬 기본 실행에는 실제 서비스가 없으며 상점과 순위는 숨긴다. 오류와 지연 응답을 직접 살펴볼 때만 `npm start -- --scenarios`를 사용한다. 대역은 출시 export에서 제외한다.

공통 파일은 addons의 원본에서 수정한다. 제품 이름, 그림과 플레이는 reference에서 주입하며 공통 코드는 reference를 참조하지 않는다. 세 홈은 `npm start -- -- --product skyway`, `npm start -- -- --product map`, `npm start -- -- --product windharbor`로 확인한다. `stage_factory`, `launch_game`, `score_provider`와 서비스 주입을 유지한다.

```sh
python3 tools/bundle.py pack --commit <검수한40자리SHA> --out /absolute/common.tar.gz
python3 /path/to/new-game/tools/bundle.py --root /path/to/new-game install --bundle /absolute/common.tar.gz
```

묶음은 계약 1.3.0(1.0.0, 1.1.0, 1.2.0 위에 설치 가능, 역방향 거부), 원본 커밋, 파일 목록과 SHA-256, SDK 출처를 기록한다. 1.1.0은 `ui_kit`(테마·모션·효과음·HUD 층·보상 연출)을, 1.2.0은 컷신 재생기, 설정의 크레딧, 디버그·playtest 빌드 전용 테스트실(`dev/`)을, 1.3.0은 설정의 진행 초기화(제품 `progress_reset` 훅, 이 기기 저장만), 우편 보상 이름 제공자(`mail_reward_name_provider`), 작은 가로 보상 카드(`compact`)를 더한다. 서버를 쓰지 않는 게임은 `settings_hidden`으로 분석, 계정, 지원코드 항목을 숨기고 `settings_items`로 자기 항목을 붙인다. 외부 링크는 `url_opener`를 거친다. 프롤로그, 엔딩, 크레딧 예제는 `--product map`에 있고, 디버그 실행에서는 F9나 설정의 테스트실로 행동과 플레이 시점 프리셋을 시험한다. 출시 export preset은 `addons/seorilabs_game/dev/**`를 빼야 한다. 검수 결과는 [설계](docs/design/2026-10-25-game-foundation/design.md)와 QA 요약을 참조한다. 파일이 바뀌거나 추가된 기존 묶음은 갱신을 거부한다. 별도 버전 태그는 만들지 않는다. 생성용 저장소는 비공개 starter-template-game이다.

현재 범위는 개발 환경 검수와 PR 병합까지다. 기기, 실제 결제, 운영 서버, 마켓 출시 검증을 포함하지 않는다.

첫 실행은 `python3 tools/run.py`로도 할 수 있습니다. `npm start`와 `npm test` 명령에는 Node.js 24가 필요합니다. 자원 준비는 네트워크를 사용하지 않으며 생성 캐시는 Git에 넣지 않습니다.
