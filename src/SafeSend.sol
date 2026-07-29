// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/*//////////////////////////////////////////////////////////////
                        DOJANG INTERFACE
    Real interface from github.com/giwa-io/dojang (MIT).
    DojangScroll on GIWA Sepolia:
    0xd5077b67dcb56caC8b270C7788FC3E6ee03F17B9
//////////////////////////////////////////////////////////////*/

/// @dev Strongly-typed alias used by Dojang for attester identifiers.
type DojangAttesterId is bytes32;

interface IDojangScroll {
    /// @notice True if `addr` holds a valid Verified Address attestation
    ///         issued by `attesterId`.
    function isVerified(address addr, DojangAttesterId attesterId) external view returns (bool);
}

interface IERC20 {
    function transferFrom(address from, address to, uint256 value) external returns (bool);
}

/**
 * @title SafeSend
 * @notice "예금주 확인" for onchain transfers on GIWA.
 *
 *         Before sending, a wallet calls `inspect(recipient)` (free, view)
 *         and shows the user what it found:
 *           - is the recipient Dojang-verified (Upbit KYC)?
 *           - is it a contract or an EOA?
 *           - has the sender ever sent to it before?
 *
 *         The user confirms what they saw. The confirmed profile is hashed
 *         and submitted together with the transfer. At execution time the
 *         contract recomputes the profile and reverts on any mismatch —
 *         so what the user approved is what actually gets enforced,
 *         even if state changed between review and execution.
 *
 * @dev    Non-custodial. This contract never holds funds; ERC-20 transfers
 *         are pulled via `transferFrom` directly from sender to recipient.
 */
contract SafeSend {
    /*//////////////////////////////////////////////////////////////
                               CONSTANTS
    //////////////////////////////////////////////////////////////*/

    /// @notice Dojang Scroll on GIWA Sepolia (read access to attestations).
    IDojangScroll public immutable DOJANG;

    /// @notice Canonical Upbit Korea attester id.
    /// @dev    keccak256("dojang.dojangattesterids.upbitkorea")
    ///         = 0xd99b42e778498aa3c9c1f6a012359130252780511687a35982e8e52735453034
    DojangAttesterId public immutable UPBIT_KOREA;

    /*//////////////////////////////////////////////////////////////
                                STORAGE
    //////////////////////////////////////////////////////////////*/

    /// @notice sender => recipient => has `sender` ever SafeSent to `recipient`.
    mapping(address => mapping(address => bool)) public hasSentBefore;

    /*//////////////////////////////////////////////////////////////
                                 TYPES
    //////////////////////////////////////////////////////////////*/

    /// @notice What the user is shown at review time.
    struct Profile {
        bool verified; // Dojang Verified Address (Upbit KYC) holder?
        bool isContract; // recipient has code?
        bool firstTime; // first SafeSend from this sender to this recipient?
    }

    /*//////////////////////////////////////////////////////////////
                                 EVENTS
    //////////////////////////////////////////////////////////////*/

    event SafeTransferExecuted(
        address indexed sender,
        address indexed recipient,
        address indexed token, // address(0) for native ETH
        uint256 amount,
        bool recipientVerified,
        bool firstTime
    );

    /*//////////////////////////////////////////////////////////////
                                 ERRORS
    //////////////////////////////////////////////////////////////*/

    /// @dev Recipient state changed between review and execution
    ///      (e.g. verification revoked, contract deployed at address).
    error ProfileMismatch(bytes32 expected, bytes32 actual);

    /// @dev Caller demanded a verified recipient but recipient is not verified.
    error RecipientNotVerified(address recipient);

    /// @dev Zero-address / zero-amount guards.
    error InvalidRecipient();
    error InvalidAmount();

    /// @dev Native transfer to recipient failed.
    error NativeTransferFailed();

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    /// @param dojangScroll DojangScroll address (GIWA Sepolia:
    ///        0xd5077b67dcb56caC8b270C7788FC3E6ee03F17B9)
    constructor(address dojangScroll) {
        DOJANG = IDojangScroll(dojangScroll);
        UPBIT_KOREA = DojangAttesterId.wrap(keccak256("dojang.dojangattesterids.upbitkorea"));
    }

    /*//////////////////////////////////////////////////////////////
                          READ (REVIEW SCREEN)
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Everything a wallet needs for the confirmation screen.
     * @dev    Free to call (view). `msg.sender`-independent fields only;
     *         pass the prospective sender explicitly for `firstTime`.
     */
    function inspect(address sender, address recipient) public view returns (Profile memory p) {
        p.verified = _isDojangVerified(recipient);
        p.isContract = recipient.code.length > 0;
        p.firstTime = !hasSentBefore[sender][recipient];
    }

    /**
     * @notice Hash of the profile the user confirmed on screen.
     *         Submit this with the transfer; execution reverts if the
     *         recipient's profile no longer matches.
     * @dev    `firstTime` is intentionally EXCLUDED from the hash:
     *         it flips as a side effect of the transfer itself and is
     *         advisory (a warning), not a safety invariant.
     */
    function profileHash(address recipient) public view returns (bytes32) {
        return keccak256(
            abi.encode(recipient, _isDojangVerified(recipient), recipient.code.length > 0)
        );
    }

    /*//////////////////////////////////////////////////////////////
                        WRITE (ENFORCED TRANSFERS)
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice ERC-20 transfer that enforces the reviewed profile.
     * @param token           ERC-20 token address.
     * @param recipient       Recipient address.
     * @param amount          Token amount.
     * @param expectedProfile `profileHash(recipient)` captured at review time.
     * @param requireVerified If true, revert unless recipient holds a
     *                        Dojang Verified Address (policy enforcement —
     *                        e.g. "KYC'd counterparties only").
     */
    function safeTransfer(
        address token,
        address recipient,
        uint256 amount,
        bytes32 expectedProfile,
        bool requireVerified
    ) external {
        bool verified = _check(recipient, amount, expectedProfile, requireVerified);
        bool firstTime = _markSent(msg.sender, recipient);

        // Pull directly sender -> recipient. No custody.
        IERC20(token).transferFrom(msg.sender, recipient, amount);

        emit SafeTransferExecuted(msg.sender, recipient, token, amount, verified, firstTime);
    }

    /**
     * @notice Native (ETH) transfer that enforces the reviewed profile.
     */
    function safeTransferNative(
        address recipient,
        bytes32 expectedProfile,
        bool requireVerified
    ) external payable {
        bool verified = _check(recipient, msg.value, expectedProfile, requireVerified);
        bool firstTime = _markSent(msg.sender, recipient);

        (bool ok,) = recipient.call{value: msg.value}("");
        if (!ok) revert NativeTransferFailed();

        emit SafeTransferExecuted(msg.sender, recipient, address(0), msg.value, verified, firstTime);
    }

    /*//////////////////////////////////////////////////////////////
                               INTERNALS
    //////////////////////////////////////////////////////////////*/

    function _check(
        address recipient,
        uint256 amount,
        bytes32 expectedProfile,
        bool requireVerified
    ) internal view returns (bool verified) {
        if (recipient == address(0)) revert InvalidRecipient();
        if (amount == 0) revert InvalidAmount();

        bytes32 actual = profileHash(recipient);
        if (actual != expectedProfile) revert ProfileMismatch(expectedProfile, actual);

        verified = _isDojangVerified(recipient);
        if (requireVerified && !verified) revert RecipientNotVerified(recipient);
    }

    function _markSent(address sender, address recipient) internal returns (bool firstTime) {
        firstTime = !hasSentBefore[sender][recipient];
        if (firstTime) hasSentBefore[sender][recipient] = true;
    }

    /// @dev Never let a Dojang-side failure brick transfers: treat any
    ///      failure as "not verified". Note the explicit code-length guard —
    ///      Solidity's try/catch cannot catch the extcodesize check revert
    ///      for calls to codeless addresses.
    function _isDojangVerified(address addr) internal view returns (bool) {
        if (address(DOJANG).code.length == 0) return false;
        try DOJANG.isVerified(addr, UPBIT_KOREA) returns (bool v) {
            return v;
        } catch {
            return false;
        }
    }
}
