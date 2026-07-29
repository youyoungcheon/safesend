# 검증 — 12개 시나리오 테스트

`forge test` 기준 12개 테스트 전체 통과. **테스트의 절반이 "막아야 할 상황에서 정확히 막는가"를 검증한다.**

## 시나리오 A — 정상 케이스: 검증된 상대 (4개)

| 테스트 | 검증 내용 |
| --- | --- |
| `test_ScenarioA_InspectShowsVerified` | 확인 화면에 도장 검증 상태가 정확히 표시되는가 |
| `test_ScenarioA_TransferSucceeds` | ERC-20 전송 성공 |
| `test_ScenarioA_NativeTransfer` | 네이티브 ETH 전송 성공 |
| `test_ScenarioA_FirstTimeFlagFlipsAfterSend` | 최초 송금 후 "보낸 적 있음"으로 전이 |

## 시나리오 B — 경고 케이스: 미검증 상대 (3개)

| 테스트 | 검증 내용 |
| --- | --- |
| `test_ScenarioB_InspectShowsUnverified` | 미검증 상태가 정확히 표시되는가 |
| `test_ScenarioB_TransferStillAllowed_WarnOnly` | 경고 모드에서는 사용자 선택 존중 (전송 허용) |
| `test_ScenarioB_PolicyModeBlocksUnverified` | 정책 모드에서 `RecipientNotVerified`로 차단 |

## 핵심 보증 — TOCTOU 감지 (2개)

| 테스트 | 검증 내용 |
| --- | --- |
| `test_RevertWhen_VerificationRevokedBetweenReviewAndExecute` | 확인↔실행 사이 **검증 취소** 시 `ProfileMismatch` revert |
| `test_RevertWhen_WrongRecipientSubstituted` | **주소 바꿔치기** 시 `ProfileMismatch` revert |

## 안전장치 — 입력 가드 & 장애 격리 (3개)

| 테스트 | 검증 내용 |
| --- | --- |
| `test_RevertWhen_ZeroAmount` | 금액 0 거부 |
| `test_RevertWhen_ZeroRecipient` | 주소 0 거부 |
| `test_DojangRevertTreatedAsUnverified` | **도장 시스템이 revert해도** 전송 기능 유지 (미검증으로 강등) |

## 빌드 환경

* Foundry (forge 1.7.x) · Solidity 0.8.28 · optimizer 200 runs
* 테스트 더블: `MockDojang`, `MockERC20` — 단, 배포본은 실제 DojangScroll에 연결
* 배포·검증: `forge script script/Deploy.s.sol --broadcast --verify` (Blockscout)

## 온체인 실증

배포 직후 실제 도장 조회 동작을 확인했다:

```bash
cast call 0x0Dc48fcA9D26566fAC32d01AA6EaA87B8B953E54 \
  "inspect(address,address)((bool,bool,bool))" <sender> <recipient> \
  --rpc-url https://sepolia-rpc.giwa.io
# → (false, false, true)  — 미검증 주소가 정확히 미검증으로 조회됨
```
