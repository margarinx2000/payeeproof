// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "./IERC20.sol";
import {NameRegistry} from "./NameRegistry.sol";

/// @title PayeeProof — protected payments with payee-code confirmation
/// @notice A payer sends tUSD8 through this contract instead of directly to
///         an address. The funds sit in a PENDING state. They are released
///         only when the payee confirms on-chain with the secret payee code
///         they registered in the NameRegistry — proof that the person
///         releasing the money is the same person the payer looked up by
///         name. If the payee never confirms inside the window the payer
///         chose, the payer reclaims every unit back. An address that is not
///         registered cannot receive a protected payment at all, so a
///         lookalike or mistyped address simply cannot be paid by mistake.
contract PayeeProof {
    enum Status {
        Pending,
        Released,
        Reclaimed
    }

    struct Payment {
        address payer;
        address payee;
        uint256 amount;
        bytes32 codeHash; // snapshot of the payee's code hash at creation
        uint64 createdAt;
        uint64 expiresAt;
        Status status;
    }

    uint64 public constant MIN_WINDOW = 60; // 1 minute
    uint64 public constant MAX_WINDOW = 30 days;

    IERC20 public immutable token;
    NameRegistry public immutable registry;

    uint256 public nextPaymentId;
    mapping(uint256 => Payment) private _payments;

    bool private _entered;

    event PaymentCreated(
        uint256 indexed id, address indexed payer, address indexed payee, uint256 amount, uint64 expiresAt
    );
    event PaymentReleased(uint256 indexed id, address indexed payee, uint256 amount);
    event PaymentReclaimed(uint256 indexed id, address indexed payer, uint256 amount);

    error PayeeNotRegistered();
    error ZeroAmount();
    error WindowTooShort();
    error WindowTooLong();
    error TransferFailed();
    error UnknownPayment();
    error NotPending();
    error NotPayee();
    error NotPayer();
    error BadCode();
    error NotExpired();
    error Reentrant();

    modifier nonReentrant() {
        if (_entered) revert Reentrant();
        _entered = true;
        _;
        _entered = false;
    }

    constructor(address token_, address registry_) {
        token = IERC20(token_);
        registry = NameRegistry(registry_);
    }

    /// @notice Create a protected payment to a REGISTERED payee.
    /// @param payee        Recipient address (must be in the NameRegistry).
    /// @param amount       Amount of tUSD8 in base units (6 decimals).
    /// @param windowSeconds How long the payee has to confirm before the
    ///                     payer can reclaim. 60 seconds to 30 days.
    /// @return id The payment id (needed to confirm or reclaim).
    function payProtected(address payee, uint256 amount, uint64 windowSeconds)
        external
        nonReentrant
        returns (uint256 id)
    {
        if (!registry.isRegistered(payee)) revert PayeeNotRegistered();
        if (amount == 0) revert ZeroAmount();
        if (windowSeconds < MIN_WINDOW) revert WindowTooShort();
        if (windowSeconds > MAX_WINDOW) revert WindowTooLong();

        if (!token.transferFrom(msg.sender, address(this), amount)) revert TransferFailed();

        id = nextPaymentId++;
        uint64 nowTs = uint64(block.timestamp);
        _payments[id] = Payment({
            payer: msg.sender,
            payee: payee,
            amount: amount,
            codeHash: registry.codeHashOf(payee),
            createdAt: nowTs,
            expiresAt: nowTs + windowSeconds,
            status: Status.Pending
        });
        emit PaymentCreated(id, msg.sender, payee, amount, nowTs + windowSeconds);
    }

    /// @notice The payee confirms receipt by submitting their payee code.
    ///         Only the payee can call this, only with the exact code whose
    ///         hash was registered (and snapshotted when the payment was
    ///         created). Releases the full amount to the payee.
    /// @param id   The payment id.
    /// @param code The payee's secret code, as registered in NameRegistry.
    function confirmReceipt(uint256 id, string calldata code) external nonReentrant {
        Payment storage p = _get(id);
        if (p.status != Status.Pending) revert NotPending();
        if (msg.sender != p.payee) revert NotPayee();
        if (keccak256(abi.encodePacked(code)) != p.codeHash) revert BadCode();

        p.status = Status.Released;
        if (!token.transfer(p.payee, p.amount)) revert TransferFailed();
        emit PaymentReleased(id, p.payee, p.amount);
    }

    /// @notice After the confirmation window lapses with no confirmation,
    ///         the payer takes the full amount back. Nobody else can.
    function reclaim(uint256 id) external nonReentrant {
        Payment storage p = _get(id);
        if (p.status != Status.Pending) revert NotPending();
        if (msg.sender != p.payer) revert NotPayer();
        if (block.timestamp <= p.expiresAt) revert NotExpired();

        p.status = Status.Reclaimed;
        if (!token.transfer(p.payer, p.amount)) revert TransferFailed();
        emit PaymentReclaimed(id, p.payer, p.amount);
    }

    /// @notice Read a payment in full.
    function paymentOf(uint256 id)
        external
        view
        returns (
            address payer,
            address payee,
            uint256 amount,
            uint64 createdAt,
            uint64 expiresAt,
            Status status
        )
    {
        Payment storage p = _get(id);
        return (p.payer, p.payee, p.amount, p.createdAt, p.expiresAt, p.status);
    }

    /// @notice Total tUSD8 currently held in pending payments.
    function pendingBalance() external view returns (uint256) {
        return token.balanceOf(address(this));
    }

    function _get(uint256 id) internal view returns (Payment storage p) {
        if (id >= nextPaymentId) revert UnknownPayment();
        p = _payments[id];
    }
}
