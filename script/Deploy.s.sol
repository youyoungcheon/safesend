// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Script, console} from "forge-std/Script.sol";
import {SafeSend} from "../src/SafeSend.sol";

/// @notice Deploys SafeSend on GIWA Sepolia wired to the REAL DojangScroll.
///
/// Usage:
///   export PRIVATE_KEY=0x...
///   forge script script/Deploy.s.sol \
///     --rpc-url https://sepolia-rpc.giwa.io \
///     --broadcast \
///     --verifier blockscout \
///     --verifier-url https://sepolia-explorer.giwa.io/api \
///     --verify
contract Deploy is Script {
    /// @dev DojangScroll on GIWA Sepolia (from github.com/giwa-io/dojang README).
    address constant DOJANG_SCROLL = 0xd5077b67dcb56caC8b270C7788FC3E6ee03F17B9;

    function run() external {
        vm.startBroadcast(vm.envUint("PRIVATE_KEY"));
        SafeSend safe = new SafeSend(DOJANG_SCROLL);
        vm.stopBroadcast();

        console.log("SafeSend deployed at:", address(safe));
        console.log("Wired to DojangScroll:", DOJANG_SCROLL);
    }
}
