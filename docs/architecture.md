# 시스템 아키텍처

```
┌─────────────┐   ① inspect (view, 무료)    ┌──────────────────────────┐
│   지갑/dApp  │ ──────────────────────────→ │  SafeSend Contract        │
│  (프론트엔드) │ ←── Profile{verified,        │  0x0Dc4...3E54            │
│             │      isContract, firstTime}  │                          │
│             │                              │   ├─ 조회 → DojangScroll  │
│             │   ② profileHash 캡처         │   │  (도장/업비트 KYC)     │
│             │ ──────────────────────────→ │   │  0xd507...17B9        │
│             │                              │   │                      │
│             │   ③ safeTransfer(+hash)      │   └─ 검증 후 직접 전달     │
│             │ ──────────────────────────→ │      sender → recipient   │
└─────────────┘      불일치 시 revert         └──────────────────────────┘

  이름 표시(up.id): 프론트엔드가 UPNameRegistry(0x091D...9628)를
  ENS 규칙(tokenId = keccak256(label))으로 정·역방향 해석
```

## 구성 요소

### 온체인 (Solidity, ~230줄)

* **SafeSend.sol** — 본체. 조회(`inspect`, `profileHash`)와 강제 전송(`safeTransfer`, `safeTransferNative`)을 제공
* 외부 의존성은 **읽기 전용 조회 1개**(DojangScroll `isVerified`)뿐 — 공격 표면 최소화
* 저장 상태는 `hasSentBefore[sender][recipient]` 매핑 하나 — 송금 이력 표시용

### 오프체인 (프론트엔드)

* 확인 화면 렌더링: `inspect` 결과 + up.id 이름 해석
* up.id는 ENS 서브도메인 표준이므로 **별도 온체인 코드 없이** 프론트엔드에서 해석한다:
  * 역방향 (주소 → 이름): `ownedTokenId(addr)` → `getLabel(bytes32(tokenId))`
  * 정방향 (이름 → 주소): `ownerOf(uint256(keccak256(label)))`

## 트랜잭션 흐름

1. **조회 (가스 0)** — 지갑이 `inspect(sender, recipient)`를 호출해 확인 화면을 구성한다
2. **확인** — 사용자가 화면의 정보를 보고 승인. 이 순간의 `profileHash(recipient)`를 캡처한다
3. **실행** — `safeTransfer*(recipient, amount, expectedProfile, requireVerified)` 호출
4. **온체인 재검증** — 컨트랙트가 현재 상태로 지문을 재계산, `expectedProfile`과 대조
   * 일치 → 발신자에서 수취인으로 직접 전달, `SafeTransferExecuted` 이벤트 발행
   * 불일치 → `ProfileMismatch` revert. **가스 외 비용 없이 전액 보호**
