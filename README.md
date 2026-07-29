# SafeSend — 온체인 예금주 확인

> 은행의 "예금주 확인"을 GIWA 체인에서 재현하는 전송 표준 PoC.
> 보내기 전 수취인의 검증 상태를 확인하고, **확인한 조건이 실행 시점에 강제**됩니다.

## 무엇을 하나

| 기능 | 설명 |
|---|---|
| `inspect(sender, recipient)` | 확인 화면용 조회 (무료). 도장 검증 여부 · 컨트랙트 여부 · 최초 송금 여부 |
| `profileHash(recipient)` | 사용자가 확인한 프로필의 해시 |
| `safeTransfer(...)` | ERC-20 전송. 확인 시점 해시와 실행 시점 상태가 다르면 **revert** |
| `safeTransferNative(...)` | 네이티브 ETH 버전 |
| `requireVerified` 플래그 | true면 도장 미검증 수취인에게 **전송 자체를 차단** (정책 강제) |

## 왜 GIWA인가

- **도장(Dojang)**: 업비트 KYC를 온체인 어테스테이션으로 발급하는, 다른 체인에 없는 신원 레이어.
  이 컨트랙트는 GIWA Sepolia의 실제 `DojangScroll`(`0xd5077b67dcb56caC8b270C7788FC3E6ee03F17B9`)을 직접 조회합니다.
- 실제 인터페이스(`isVerified(address, DojangAttesterId)`)와 업비트 attester ID
  (`keccak256("dojang.dojangattesterids.upbitkorea")`)를 [giwa-io/dojang](https://github.com/giwa-io/dojang) 저장소에서 그대로 사용.
- Upbit Web3 Names(up.id)는 ENS 표준이라 프론트엔드에서 viem/ethers의 기본 ENS 기능으로 해석
  (별도 온체인 코드 불필요 — 공식 문서 명시).

## 핵심 보증 (데모의 하이라이트)

```
1) 사용자가 수취인 확인 (검증됨 ✓) → 해시 캡처
2) 그 사이 수취인의 고객인증 만료 → Verified Address 취소
3) 실행 → ProfileMismatch revert
```

GIWA ID는 인증 만료 시 30일 유예 후 **타인이 같은 이름을 취득할 수 있는** 구조라
(공식 문서), "확인 시점 조건의 실행 시점 강제"는 이 생태계에서 실질적인 안전장치입니다.

## 실행

```bash
forge test                        # 12개 테스트 전부 통과
forge script script/Demo.s.sol -vv  # 시나리오 A/B + 정책모드 + 핵심보증 데모
```

## GIWA Sepolia 배포

```bash
# 0) 준비: 배포용 지갑 프라이빗 키 + faucet.giwa.io 테스트 ETH
export PRIVATE_KEY=0x...

# 1) 배포 + 익스플로러 검증(Verify)까지 한 번에
forge script script/Deploy.s.sol \
  --rpc-url https://sepolia-rpc.giwa.io \
  --broadcast \
  --verifier blockscout \
  --verifier-url https://sepolia-explorer.giwa.io/api \
  --verify

# 2) 배포 후 실제 도장 조회 동작 확인
cast call <배포주소> "inspect(address,address)((bool,bool,bool))" <내주소> <아무주소> \
  --rpc-url https://sepolia-rpc.giwa.io
```

## 구조

```
src/SafeSend.sol        # 본체 (~230줄, non-custodial)
test/SafeSend.t.sol     # 12개 테스트 + MockDojang/MockERC20
script/Deploy.s.sol     # GIWA Sepolia 배포 (실제 DojangScroll 연결)
script/Demo.s.sol       # 시나리오 내레이션 데모
```

## 정직한 한계

- 도장은 PII를 노출하지 않으므로 **실명("홍길동")은 표시 불가** — 검증 사실만 표시
- 사용자가 잘못된 상대를 "맞다"고 확인하면 막을 수 없음 (의도적 실수)
- up.id 이름 해석은 프론트엔드(ENS 라이브러리) 몫 — 온체인 강제는 주소·검증상태 기준
- 지갑/dApp이 채택해야 의미가 생김 (SDK/위젯은 다음 단계)

## 로드맵

PoC(현재) → 도장 Verified Balance 연계(한도 확인) → 이름↔주소 이력 경고 →
지갑 SDK → ERC 표준 제안 → 타 OP Stack 체인 확장(Base·Optimism)
