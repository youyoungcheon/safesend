# 핵심 메커니즘 — 확인 시점 조건의 실행 시점 강제

## 인터페이스

```solidity
// ① 확인 화면용 조회 (무료)
function inspect(address sender, address recipient)
    external view returns (Profile memory);
// Profile { bool verified; bool isContract; bool firstTime; }

// ② 사용자가 확인한 프로필의 지문
function profileHash(address recipient) public view returns (bytes32);
// = keccak256(abi.encode(recipient, isDojangVerified(recipient), recipient.code.length > 0))

// ③ 실행 — 지문 불일치 시 ProfileMismatch로 revert
function safeTransfer(
    address token, address recipient, uint256 amount,
    bytes32 expectedProfile, bool requireVerified
) external;

function safeTransferNative(
    address recipient, bytes32 expectedProfile, bool requireVerified
) external payable;
```

## TOCTOU 차단

실행 트랜잭션이 `expectedProfile`을 온체인에서 재계산·대조한다. 확인과 실행 사이에 다음 중 하나라도 발생하면 거래 전체가 revert된다:

* 수취인의 **고객인증(KYC)이 취소·만료**됨 → 지문의 `verified` 비트 변화
* **주소가 바꿔치기**됨 (클립보드 하이재킹 등) → 지문의 `recipient` 변화
* 해당 주소에 **컨트랙트가 배포**됨 → 지문의 `isContract` 비트 변화

이것이 GIWA 생태계에서 특히 중요한 이유: 고객인증 만료 시 30일 유예 후 **타인이 같은 up.id 이름을 취득할 수 있는 구조**이므로, "어제 확인한 그 이름"이 오늘 다른 사람일 수 있다. SafeSend는 확인 시점과 실행 시점의 일치를 온체인에서 보증한다.

## 설계 디테일

### `firstTime`은 지문에서 의도적으로 제외

최초 송금 여부는 전송 자체의 부수효과로 뒤집히는 값이다. 지문에 포함하면 정상 거래도 실패하므로, 안전 불변식이 아닌 **경고(advisory)** 로 취급한다.

### 정책 모드 (`requireVerified`)

`true`로 호출하면 도장 미보유 수취인에게 `RecipientNotVerified`로 전송 자체를 차단한다. "KYC 검증된 상대에게만 지급"을 UI 권고가 아닌 **코드 수준에서 강제** — 기업 지급, 컴플라이언스 요구 환경으로 확장 가능한 레일이다.

### 장애 격리

```solidity
function _isDojangVerified(address addr) internal view returns (bool) {
    if (address(DOJANG).code.length == 0) return false;
    try DOJANG.isVerified(addr, UPBIT_KOREA) returns (bool v) { return v; }
    catch { return false; }
}
```

도장 시스템 호출 실패는 "미검증"으로 강등 처리된다. 신원 레이어의 장애가 송금 기능 전체를 마비시키지 않는다. (codeless 주소 호출의 extcodesize revert는 try/catch로 잡히지 않으므로 명시적 code-length 가드를 둔다.)

## 커스텀 에러

| 에러 | 발생 조건 |
| --- | --- |
| `ProfileMismatch(expected, actual)` | 확인 시점과 실행 시점의 수취인 상태 불일치 |
| `RecipientNotVerified(recipient)` | 정책 모드에서 미검증 수취인 |
| `InvalidRecipient()` / `InvalidAmount()` | 주소 0 / 금액 0 가드 |
| `NativeTransferFailed()` | 수취인의 ETH 수신 거부 |
