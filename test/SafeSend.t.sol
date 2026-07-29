// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {SafeSend, IDojangScroll, DojangAttesterId, IERC20} from "../src/SafeSend.sol";

/*//////////////////////////////////////////////////////////////
                              MOCKS
//////////////////////////////////////////////////////////////*/

/// @dev Mimics DojangScroll: per-address verification flags, settable in tests
///      (on GIWA Sepolia the real issuer is Upbit; here we play the issuer).
contract MockDojangScroll is IDojangScroll {
    mapping(address => bool) public flags;

    function set(address addr, bool v) external {
        flags[addr] = v;
    }

    function isVerified(address addr, DojangAttesterId) external view returns (bool) {
        return flags[addr];
    }
}

contract MockERC20 is IERC20 {
    string public constant name = "Test KRW Stable";
    string public constant symbol = "tKRW";
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    function mint(address to, uint256 v) external {
        balanceOf[to] += v;
    }

    function approve(address spender, uint256 v) external returns (bool) {
        allowance[msg.sender][spender] = v;
        return true;
    }

    function transferFrom(address from, address to, uint256 v) external returns (bool) {
        require(balanceOf[from] >= v, "balance");
        require(allowance[from][msg.sender] >= v, "allowance");
        allowance[from][msg.sender] -= v;
        balanceOf[from] -= v;
        balanceOf[to] += v;
        return true;
    }
}

/*//////////////////////////////////////////////////////////////
                              TESTS
//////////////////////////////////////////////////////////////*/

contract SafeSendTest is Test {
    MockDojangScroll dojang;
    MockERC20 krw;
    SafeSend safe;

    address alice = makeAddr("alice"); // sender
    address bob = makeAddr("bob"); // verified recipient   (scenario A)
    address mallory = makeAddr("mallory"); // unverified recipient (scenario B)

    function setUp() public {
        dojang = new MockDojangScroll();
        krw = new MockERC20();
        safe = new SafeSend(address(dojang));

        dojang.set(bob, true); // bob holds a Verified Address

        krw.mint(alice, 1_000_000e18);
        vm.prank(alice);
        krw.approve(address(safe), type(uint256).max);
        vm.deal(alice, 100 ether);
    }

    /*////////////////////////////////////////////////////////////
        Scenario A — verified recipient, happy path
    ////////////////////////////////////////////////////////////*/

    function test_ScenarioA_InspectShowsVerified() public view {
        SafeSend.Profile memory p = safe.inspect(alice, bob);
        assertTrue(p.verified, "bob must show as Dojang-verified");
        assertFalse(p.isContract, "bob is an EOA");
        assertTrue(p.firstTime, "no prior SafeSend from alice to bob");
    }

    function test_ScenarioA_TransferSucceeds() public {
        bytes32 h = safe.profileHash(bob);

        vm.prank(alice);
        safe.safeTransfer(address(krw), bob, 100_000e18, h, false);

        assertEq(krw.balanceOf(bob), 100_000e18);
        assertEq(krw.balanceOf(alice), 900_000e18);
    }

    function test_ScenarioA_FirstTimeFlagFlipsAfterSend() public {
        bytes32 h = safe.profileHash(bob);
        vm.prank(alice);
        safe.safeTransfer(address(krw), bob, 1e18, h, false);

        SafeSend.Profile memory p = safe.inspect(alice, bob);
        assertFalse(p.firstTime, "second send must not warn first-time");
        // ...but for a different sender it is still a first send:
        assertTrue(safe.inspect(mallory, bob).firstTime);
    }

    function test_ScenarioA_NativeTransfer() public {
        bytes32 h = safe.profileHash(bob);
        vm.prank(alice);
        safe.safeTransferNative{value: 1 ether}(bob, h, false);
        assertEq(bob.balance, 1 ether);
    }

    /*////////////////////////////////////////////////////////////
        Scenario B — unverified recipient
    ////////////////////////////////////////////////////////////*/

    function test_ScenarioB_InspectShowsUnverified() public view {
        SafeSend.Profile memory p = safe.inspect(alice, mallory);
        assertFalse(p.verified, "mallory must show as unverified");
        assertTrue(p.firstTime);
    }

    function test_ScenarioB_TransferStillAllowed_WarnOnly() public {
        // Default mode: warn, don't block. User decides.
        bytes32 h = safe.profileHash(mallory);
        vm.prank(alice);
        safe.safeTransfer(address(krw), mallory, 5e18, h, false);
        assertEq(krw.balanceOf(mallory), 5e18);
    }

    function test_ScenarioB_PolicyModeBlocksUnverified() public {
        // requireVerified=true: "KYC'd counterparties only" — enforced by code.
        bytes32 h = safe.profileHash(mallory);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(SafeSend.RecipientNotVerified.selector, mallory));
        safe.safeTransfer(address(krw), mallory, 5e18, h, true);
    }

    /*////////////////////////////////////////////////////////////
        Core guarantee — review/execute consistency
    ////////////////////////////////////////////////////////////*/

    function test_RevertWhen_VerificationRevokedBetweenReviewAndExecute() public {
        // Alice reviews bob while he is verified…
        bytes32 reviewed = safe.profileHash(bob);

        // …but his Verified Address gets revoked before execution
        // (real case: KYC expiry — GIWA ID has a revocation flow).
        dojang.set(bob, false);

        vm.prank(alice);
        vm.expectRevert(); // ProfileMismatch(expected, actual)
        safe.safeTransfer(address(krw), bob, 100e18, reviewed, false);
    }

    function test_RevertWhen_WrongRecipientSubstituted() public {
        // Alice reviewed BOB's profile, but a manipulated frontend
        // submits MALLORY as recipient with bob's reviewed hash.
        bytes32 reviewedBob = safe.profileHash(bob);

        vm.prank(alice);
        vm.expectRevert(); // hash binds the recipient address itself
        safe.safeTransfer(address(krw), mallory, 100e18, reviewedBob, false);
    }

    function test_RevertWhen_ZeroAmount() public {
        bytes32 h = safe.profileHash(bob);
        vm.prank(alice);
        vm.expectRevert(SafeSend.InvalidAmount.selector);
        safe.safeTransfer(address(krw), bob, 0, h, false);
    }

    function test_RevertWhen_ZeroRecipient() public {
        vm.prank(alice);
        vm.expectRevert(SafeSend.InvalidRecipient.selector);
        safe.safeTransfer(address(krw), address(0), 1e18, bytes32(0), false);
    }

    /*////////////////////////////////////////////////////////////
        Robustness — Dojang failure must not brick transfers
    ////////////////////////////////////////////////////////////*/

    function test_DojangRevertTreatedAsUnverified() public {
        // Deploy SafeSend pointed at an address with no code:
        // the try/catch must degrade to "not verified", not brick.
        SafeSend hardened = new SafeSend(address(0xdead));
        SafeSend.Profile memory p = hardened.inspect(alice, bob);
        assertFalse(p.verified);

        vm.startPrank(alice);
        krw.approve(address(hardened), type(uint256).max);
        hardened.safeTransfer(address(krw), bob, 1e18, hardened.profileHash(bob), false);
        vm.stopPrank();
        assertEq(krw.balanceOf(bob), 1e18);
    }
}
