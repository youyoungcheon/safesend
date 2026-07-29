# 한계와 로드맵

## 정직한 한계

* **실명("홍길동") 표시 불가** — 도장은 PII를 노출하지 않는다. 표시 가능한 것은 검증 사실과 up.id 이름뿐이며, 이는 프라이버시를 지키면서 신뢰만 온체인으로 옮기는 GIWA 설계와 정합적이다
* **의도적 실수는 막을 수 없음** — 사용자가 잘못된 상대를 "맞다"고 확인하면 컨트랙트는 그 확인을 존중한다
* **지갑/dApp 채택이 가치의 관건** — SafeSend는 내장될 때 가치가 완성되는 인프라다. SDK/위젯화가 다음 단계다

## 로드맵

| 시기 | 마일스톤 | 내용 |
| --- | --- | --- |
| **NOW** | PoC 배포·검증 완료 | 도장·up.id 실연동, 12개 테스트, 웹 데모 작동 |
| +3개월 | Verified Balance 연계 | 도장의 검증 잔고 어테스테이션 기반 **한도 확인 송금** |
| +6개월 | 지갑 SDK / 위젯 | GIWA 월렛 인앱 탑재, dApp 3줄 통합 |
| +9개월 | 이상거래 경고 | 이름↔주소 이력·송금 패턴 기반 AI 경고 |
| +12개월 | ERC 표준 제안 | 검증 송금 인터페이스 표준화, 타 OP Stack 체인(Base·Optimism) 확장 |

## 성장 지표 (TVL 대신)

SafeSend는 non-custodial이라 TVL이 구조적으로 0이다. 성장은 **송금 흐름의 점유율**로 측정한다:

1. SafeSend 경유 트랜잭션 수 (= 도장 조회 수 — GIWA 신원 레이어의 사용 실적과 정렬)
2. 연동 지갑·dApp 수
3. 정책 모드가 차단한 위험 송금 건수
4. 확인 후 송금 전환율 (경고 무시율)

## 저장소 구조

```
safesend/
├── src/SafeSend.sol        # 본체 (~230줄, non-custodial)
├── test/SafeSend.t.sol     # 12개 테스트 + MockDojang/MockERC20
├── script/Deploy.s.sol     # GIWA Sepolia 배포 (실제 DojangScroll 연결)
├── script/Demo.s.sol       # 시나리오 내레이션 데모
├── ui/index.html           # 은행 앱 스타일 웹 데모 (도장·up.id 실연동)
└── docs/                   # 본 기술 문서 (GitBook)
```
