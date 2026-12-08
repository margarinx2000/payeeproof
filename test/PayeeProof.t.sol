// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {NameRegistry} from "../src/NameRegistry.sol";
import {PayeeProof} from "../src/PayeeProof.sol";

/// @notice Tiny ERC-20 mock with 6 decimals, like tUSD8.
contract MockUSD {
    string public name = "Mock USD8";
    string public symbol = "mtUSD8";
    uint8 public decimals = 6;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 amount);
    event Approval(address indexed owner, address indexed spender, uint256 amount);

    function mint(address to, uint256 amount) external {
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _move(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        require(allowed >= amount, "allowance");
        allowance[from][msg.sender] = allowed - amount;
        _move(from, to, amount);
        return true;
    }

    function _move(address from, address to, uint256 amount) internal {
        require(balanceOf[from] >= amount, "balance");
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
    }
}

contract PayeeProofTest is Test {
    NameRegistry registry;
    PayeeProof proof;
    MockUSD usd;

    address payer = address(0xAA11);
    address payee = address(0xBEEF);
    address stranger = address(0x57A9);

    string constant CODE = "sari-secret-7";
    bytes32 codeHash;

    function setUp() public {
        registry = new NameRegistry();
        usd = new MockUSD();
        proof = new PayeeProof(address(usd), address(registry));
        codeHash = keccak256(abi.encodePacked(CODE));

        usd.mint(payer, 100e6); // 100.00
        vm.prank(payer);
        usd.approve(address(proof), type(uint256).max);

        vm.prank(payee);
        registry.register("Sari Wulandari", codeHash);
    }

    function _pay(uint256 amount, uint64 window) internal returns (uint256 id) {
        vm.prank(payer);
        id = proof.payProtected(payee, amount, window);
    }

    // --- registry ---

    function test_lookupShowsRegisteredName() public view {
        (string memory name_, bytes32 hash_, bool reg, ) = registry.payeeOf(payee);
        assertEq(name_, "Sari Wulandari");
        assertEq(hash_, codeHash);
        assertTrue(reg);
    }

    function test_lookupUnregisteredIsEmpty() public view {
        (string memory name_, , bool reg, ) = registry.payeeOf(stranger);
        assertEq(name_, "");
        assertFalse(reg);
    }

    // --- creating payments ---

    function test_unregisteredPayeeCannotBePaid() public {
        vm.prank(payer);
        vm.expectRevert(PayeeProof.PayeeNotRegistered.selector);
        proof.payProtected(stranger, 1e6, 3600);
    }

    function test_paymentHoldsFundsInContract() public {
        uint256 id = _pay(2.5e6, 3600);
        assertEq(usd.balanceOf(address(proof)), 2.5e6);
        assertEq(usd.balanceOf(payer), 97.5e6);
        (, , uint256 amount, , uint64 expiresAt, PayeeProof.Status status) = proof.paymentOf(id);
        assertEq(amount, 2.5e6);
        assertEq(expiresAt, uint64(block.timestamp) + 3600);
        assertEq(uint8(status), uint8(PayeeProof.Status.Pending));
    }

    function test_zeroAmountReverts() public {
        vm.prank(payer);
        vm.expectRevert(PayeeProof.ZeroAmount.selector);
        proof.payProtected(payee, 0, 3600);
    }

    function test_windowTooShortReverts() public {
        vm.prank(payer);
        vm.expectRevert(PayeeProof.WindowTooShort.selector);
        proof.payProtected(payee, 1e6, 59);
    }

    function test_windowTooLongReverts() public {
        vm.prank(payer);
        vm.expectRevert(PayeeProof.WindowTooLong.selector);
        proof.payProtected(payee, 1e6, 30 days + 1);
    }

    // --- confirm / release ---

    function test_confirmWithCorrectCodeReleases() public {
        uint256 id = _pay(2.5e6, 3600);
        vm.prank(payee);
        proof.confirmReceipt(id, CODE);
        assertEq(usd.balanceOf(payee), 2.5e6);
        assertEq(usd.balanceOf(address(proof)), 0);
        (, , , , , PayeeProof.Status status) = proof.paymentOf(id);
        assertEq(uint8(status), uint8(PayeeProof.Status.Released));
    }

    function test_confirmWithWrongCodeReverts() public {
        uint256 id = _pay(1e6, 3600);
        vm.prank(payee);
        vm.expectRevert(PayeeProof.BadCode.selector);
        proof.confirmReceipt(id, "not-the-code");
    }

    function test_confirmByNonPayeeReverts() public {
        uint256 id = _pay(1e6, 3600);
        vm.prank(stranger);
        vm.expectRevert(PayeeProof.NotPayee.selector);
        proof.confirmReceipt(id, CODE);
    }

    function test_doubleConfirmReverts() public {
        uint256 id = _pay(1e6, 3600);
        vm.prank(payee);
        proof.confirmReceipt(id, CODE);
        vm.prank(payee);
        vm.expectRevert(PayeeProof.NotPending.selector);
        proof.confirmReceipt(id, CODE);
    }

    function test_codeRotationKeepsSnapshotForOpenPayment() public {
        uint256 id = _pay(1e6, 3600);
        // Payee rotates their code AFTER the payment was created.
        vm.prank(payee);
        registry.register("Sari Wulandari", keccak256(abi.encodePacked("new-code-9")));
        // The open payment still confirms with the ORIGINAL code.
        vm.prank(payee);
        proof.confirmReceipt(id, CODE);
        assertEq(usd.balanceOf(payee), 1e6);
    }

    // --- reclaim ---

    function test_reclaimBeforeExpiryReverts() public {
        uint256 id = _pay(1e6, 3600);
        vm.prank(payer);
        vm.expectRevert(PayeeProof.NotExpired.selector);
        proof.reclaim(id);
    }

    function test_reclaimAfterExpiryReturnsEverything() public {
        uint256 id = _pay(1.25e6, 60);
        vm.warp(block.timestamp + 61);
        vm.prank(payer);
        proof.reclaim(id);
        assertEq(usd.balanceOf(payer), 100e6);
        assertEq(usd.balanceOf(address(proof)), 0);
        (, , , , , PayeeProof.Status status) = proof.paymentOf(id);
        assertEq(uint8(status), uint8(PayeeProof.Status.Reclaimed));
    }

    function test_reclaimByNonPayerReverts() public {
        uint256 id = _pay(1e6, 60);
        vm.warp(block.timestamp + 61);
        vm.prank(stranger);
        vm.expectRevert(PayeeProof.NotPayer.selector);
        proof.reclaim(id);
    }

    function test_confirmAfterReclaimReverts() public {
        uint256 id = _pay(1e6, 60);
        vm.warp(block.timestamp + 61);
        vm.prank(payer);
        proof.reclaim(id);
        vm.prank(payee);
        vm.expectRevert(PayeeProof.NotPending.selector);
        proof.confirmReceipt(id, CODE);
    }

    function test_unknownPaymentReverts() public {
        vm.prank(payee);
        vm.expectRevert(PayeeProof.UnknownPayment.selector);
        proof.confirmReceipt(999, CODE);
    }

    function test_deregisteredPayeeCannotReceiveNewPayments() public {
        vm.prank(payee);
        registry.deregister();
        vm.prank(payer);
        vm.expectRevert(PayeeProof.PayeeNotRegistered.selector);
        proof.payProtected(payee, 1e6, 3600);
    }
}
