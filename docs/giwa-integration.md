# GIWA 통합 (도장 · up.id)

SafeSend는 목(mock)이 아니라 **GIWA Sepolia의 실제 인프라 컨트랙트**와 연동되어 작동한다.

## 연동 주소

| 구성요소 | 주소 (GIWA Sepolia) | 용도 |
| --- | --- | --- |
| **SafeSend** | [`0x0Dc48fcA9D26566fAC32d01AA6EaA87B8B953E54`](https://sepolia-explorer.giwa.io/address/0x0Dc48fcA9D26566fAC32d01AA6EaA87B8B953E54) | 본체 (Verified ✓) |
| DojangScroll | [`0xd5077b67dcb56caC8b270C7788FC3E6ee03F17B9`](https://sepolia-explorer.giwa.io/address/0xd5077b67dcb56caC8b270C7788FC3E6ee03F17B9) | 도장(KYC 어테스테이션) 조회 |
| UPNameRegistry | [`0x091D00004f21eb2Fc30964A8a4995692d9b49628`](https://sepolia-explorer.giwa.io/address/0x091D00004f21eb2Fc30964A8a4995692d9b49628) | up.id 이름 해석 (ENS 호환) |

## 도장 (Dojang) — 신원 검증

도장은 업비트 KYC를 온체인 어테스테이션으로 발급하는 GIWA의 신원 레이어다. SafeSend는 [giwa-io/dojang](https://github.com/giwa-io/dojang)의 실제 인터페이스를 그대로 사용한다:

```solidity
interface IDojangScroll {
    function isVerified(address addr, DojangAttesterId attesterId)
        external view returns (bool);
}
```

**검증 기준은 업비트 attester로 고정한다:**

```solidity
UPBIT_KOREA = DojangAttesterId.wrap(
    keccak256("dojang.dojangattesterids.upbitkorea")
);
// = 0xd99b42e778498aa3c9c1f6a012359130252780511687a35982e8e52735453034
```

테스트넷 플레이그라운드에서 발급되는 체험용 도장(테스트 attester)은 검증으로 인정하지 않는다. 도장의 가치는 "누가 찍었는가"에서 나오며, 신뢰의 뿌리를 실명 확인 기관(업비트)으로 고정하는 것이 이 설계의 핵심이다.

## Upbit Web3 Names (up.id) — 예금주 이름

up.id는 KYC 검증된 지갑에만 발급되는 사용자 이름으로, ENS 프로토콜 위에 `up.id` 도메인의 서브도메인으로 등록된다. ENS 표준이므로 온체인 코드 없이 프론트엔드에서 해석한다:

```javascript
// 역방향: 주소 → "name.up.id" (예금주 이름 표시)
tokenId = ownedTokenId(addr)
label   = getLabel(bytes32(tokenId))

// 정방향: "name.up.id" → 주소 (이름으로 송금)
owner = ownerOf(uint256(keccak256(label)))
```

이름과 검증은 별개 레이어로 취급한다 — **up.id는 편의성, 도장 검증은 보안**. 확인 화면은 두 가지를 모두 표시하되, 정책 강제는 도장 기준으로만 수행한다.
