# SafeSend — 개요

> 은행의 '예금주 확인'을 GIWA 온체인 송금에 이식한 안전송금 레이어

**Verified Contract (GIWA Sepolia):** [`0x0Dc48fcA9D26566fAC32d01AA6EaA87B8B953E54`](https://sepolia-explorer.giwa.io/address/0x0Dc48fcA9D26566fAC32d01AA6EaA87B8B953E54)

## 문제 정의

온체인 송금은 수취인이 42자 16진수 주소로만 표현되며, 실행 후 취소·환불·중재가 불가능하다. 은행 이체의 기본 안전장치인 **예금주 확인**에 해당하는 온체인 프리미티브는 존재하지 않았다.

나아가 확인 절차가 있더라도 근본 문제가 하나 더 남는다. **확인 시점과 실행 시점 사이에 수취인의 상태가 변할 수 있다**(TOCTOU, Time-of-Check to Time-of-Use). 이는 UI 경고만으로는 해결되지 않으며, 실행 시점에 온체인에서 강제되어야 한다.

## SafeSend가 제공하는 것

| 기능 | 설명 |
| --- | --- |
| `inspect(sender, recipient)` | 확인 화면용 조회 (무료 view). 도장 검증 여부 · 컨트랙트 여부 · 최초 송금 여부 |
| `profileHash(recipient)` | 사용자가 확인한 프로필의 해시(지문) |
| `safeTransfer(...)` | ERC-20 전송. 확인 시점 지문과 실행 시점 상태가 다르면 **revert** |
| `safeTransferNative(...)` | 네이티브 ETH 버전 |
| `requireVerified` 플래그 | true면 도장 미검증 수취인에게 **전송 자체를 차단** (정책 강제) |

## 설계 원칙: Non-custodial

SafeSend는 자금을 보관하지 않는다. ERC-20은 `transferFrom`으로, 네이티브 ETH는 `call`로 **발신자 → 수취인 직접 전달**되며, 컨트랙트는 검증 게이트 역할만 수행한다. TVL이 0인 것은 설계의 결과다 — 해킹으로 털릴 금고 자체가 없다.

## 빠른 시작

```bash
forge test                          # 12개 테스트 전체 통과
forge script script/Demo.s.sol -vv  # 시나리오 A/B + 정책모드 + 핵심보증 데모
```
