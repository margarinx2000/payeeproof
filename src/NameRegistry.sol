// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title NameRegistry — the Confirmation of Payee directory for Aevum
/// @notice A payee registers their address ONCE with a display name and the
///         hash of a secret payee code. Before paying, anyone can look an
///         address up and see the name that address claims, so a payer can
///         check "is this really the person I mean to pay?" before signing.
/// @dev The registry stores only the keccak256 hash of the payee code, never
///      the code itself. The code is what the payee later submits to release
///      a protected payment in PayeeProof.
contract NameRegistry {
    struct Payee {
        string displayName;
        bytes32 codeHash; // keccak256(abi.encodePacked(payeeCode))
        bool registered;
        uint64 registeredAt;
    }

    mapping(address => Payee) private _payees;

    event PayeeRegistered(address indexed payee, string displayName, uint64 registeredAt);
    event PayeeUpdated(address indexed payee, string displayName);
    event PayeeDeregistered(address indexed payee);

    error EmptyName();
    error EmptyCodeHash();
    error NotRegistered();

    /// @notice Register (or re-register) the caller's address with a display
    ///         name and the hash of their payee code. Re-registering rotates
    ///         the name and code; payments already created keep the code hash
    ///         they snapshot at creation time.
    /// @param displayName Human-readable name shown to payers at lookup time.
    /// @param codeHash    keccak256(abi.encodePacked(yourSecretCode)).
    function register(string calldata displayName, bytes32 codeHash) external {
        if (bytes(displayName).length == 0) revert EmptyName();
        if (codeHash == bytes32(0)) revert EmptyCodeHash();

        Payee storage p = _payees[msg.sender];
        bool firstTime = !p.registered;
        p.displayName = displayName;
        p.codeHash = codeHash;
        p.registered = true;
        if (firstTime) {
            p.registeredAt = uint64(block.timestamp);
            emit PayeeRegistered(msg.sender, displayName, p.registeredAt);
        } else {
            emit PayeeUpdated(msg.sender, displayName);
        }
    }

    /// @notice Remove the caller's registration. Protected payments can no
    ///         longer be created to a deregistered address.
    function deregister() external {
        if (!_payees[msg.sender].registered) revert NotRegistered();
        delete _payees[msg.sender];
        emit PayeeDeregistered(msg.sender);
    }

    /// @notice Look up an address before paying it.
    /// @return displayName The name the address registered ("" if none).
    /// @return codeHash    Hash of the payee's confirmation code.
    /// @return registered  True if the address is in the registry.
    /// @return registeredAt Registration timestamp (0 if none).
    function payeeOf(address account)
        external
        view
        returns (string memory displayName, bytes32 codeHash, bool registered, uint64 registeredAt)
    {
        Payee storage p = _payees[account];
        return (p.displayName, p.codeHash, p.registered, p.registeredAt);
    }

    function isRegistered(address account) external view returns (bool) {
        return _payees[account].registered;
    }

    function codeHashOf(address account) external view returns (bytes32) {
        return _payees[account].codeHash;
    }
}
