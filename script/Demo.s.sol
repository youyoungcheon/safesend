// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Script, console} from "forge-std/Script.sol";
import {SafeSend} from "../src/SafeSend.sol";
import {MockDojangScroll, MockERC20} from "../test/SafeSend.t.sol";

/// @notice End-to-end walkthrough of scenarios A & B on a local chain.
///         (On GIWA Sepolia the MockDojangScroll role is played by the real
///          DojangScroll + Upbit-issued attestations.)
///
/// Usage:  forge script script/Demo.s.sol -vv
contract Demo is Script {
    function run() external {
        // ---- cast ------------------------------------------------------
        address alice = makeAddr("alice"); // sender
        address bob = makeAddr("bob"); // KYC-verified friend
        address mallory = makeAddr("mallory"); // unknown, unverified address

        // ---- stage -----------------------------------------------------
        MockDojangScroll dojang = new MockDojangScroll();
        MockERC20 krw = new MockERC20(); // stand-in for a KRW stablecoin
        SafeSend safe = new SafeSend(address(dojang));

        dojang.set(bob, true); // Upbit issues bob a Verified Address
        krw.mint(alice, 1_000_000e18);
        vm.startPrank(alice);
        krw.approve(address(safe), type(uint256).max);

        console.log(unicode"=== 시나리오 A: 검증된 상대에게 송금 ===");
        SafeSend.Profile memory pb = safe.inspect(alice, bob);
        console.log(unicode"  [확인 화면] 받는 사람: bob");
        console.log(unicode"    도장 검증됨:", pb.verified);
        console.log(unicode"    컨트랙트 여부:", pb.isContract);
        console.log(unicode"    최초 송금:", pb.firstTime);

        bytes32 hb = safe.profileHash(bob);
        safe.safeTransfer(address(krw), bob, 100_000e18, hb, false);
        console.log(unicode"  [전송 완료] bob 잔액:", krw.balanceOf(bob) / 1e18, "tKRW");

        console.log("");
        console.log(unicode"=== 시나리오 B: 미검증 상대 ===");
        SafeSend.Profile memory pm = safe.inspect(alice, mallory);
        console.log(unicode"  [확인 화면] 받는 사람: mallory");
        console.log(unicode"    도장 검증됨:", pm.verified);
        console.log(unicode"    최초 송금:", pm.firstTime);
        console.log(unicode"  -> 경고 표시. 사용자가 계속 진행 선택 가능 (warn-only)");

        bytes32 hm = safe.profileHash(mallory);
        safe.safeTransfer(address(krw), mallory, 5_000e18, hm, false);
        console.log(unicode"  [전송 완료] mallory 잔액:", krw.balanceOf(mallory) / 1e18, "tKRW");

        console.log("");
        console.log(unicode"=== 정책 모드: 검증된 상대에게만 지급 ===");
        console.log(unicode"  requireVerified=true 로 mallory에게 시도...");
        try safe.safeTransfer(address(krw), mallory, 1e18, safe.profileHash(mallory), true) {
            console.log(unicode"  (도달 불가)");
        } catch {
            console.log(unicode"  -> revert: RecipientNotVerified. 코드가 정책을 강제함");
        }

        console.log("");
        console.log(unicode"=== 핵심 보증: 검토와 실행 사이 상태 변화 감지 ===");
        bytes32 reviewed = safe.profileHash(bob);
        console.log(unicode"  1) alice가 bob(검증됨)을 확인하고 해시 캡처");
        vm.stopPrank();
        dojang.set(bob, false);
        console.log(unicode"  2) 그 사이 bob의 고객인증이 만료되어 검증 취소");
        vm.prank(alice);
        try safe.safeTransfer(address(krw), bob, 100e18, reviewed, false) {
            console.log(unicode"  (도달 불가)");
        } catch {
            console.log(unicode"  3) -> revert: ProfileMismatch. 확인한 조건이 실행 시점에 강제됨");
        }
    }
}
