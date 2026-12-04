// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test, console2} from "forge-std/Test.sol";
import {Denial} from "../src/20-Denial.sol";
import {DenialAttack} from "../src/attackers/DenialAttack.sol";

contract RevertingPartner {
    receive() external payable {
        revert("Refunds unused gas, so Denial still pays owner!");
    }
}

contract DenialTest is Test {
    Denial public denial;
    DenialAttack public attackerContract;

    uint256 public initialDeposit = 0.001 ether;

    function setUp() public {
        denial = new Denial();
        vm.deal(address(denial), initialDeposit);
        attackerContract = new DenialAttack();
    }

    function test_PlainRevertDoesNotBlockOwner() public {
        RevertingPartner revertingPartner = new RevertingPartner();
        denial.setWithdrawPartner(address(revertingPartner));

        uint256 ownerBalanceBefore = denial.owner().balance;
        uint256 expectedShare = initialDeposit / 100;

        // Even though partner reverts, REVERT refunds unused gas and Denial ignores the bool return
        (bool ok,) = address(denial).call{gas: 1_000_000}(abi.encodeWithSignature("withdraw()"));
        assertTrue(ok, "withdraw() should still succeed when partner only calls revert()");
        assertEq(denial.owner().balance, ownerBalanceBefore + expectedShare, "Owner should still be paid");
    }

    function test_InvalidOpcodeDeniesWithdrawWithOneMillionGas() public {
        denial.setWithdrawPartner(address(attackerContract));
        assertEq(denial.partner(), address(attackerContract));

        uint256 ownerBalanceBefore = denial.owner().balance;

        // Ethernaut verifies Denial by calling withdraw() with <= 1,000,000 gas
        (bool ok,) = address(denial).call{gas: 1_000_000}(abi.encodeWithSignature("withdraw()"));

        assertFalse(ok, "withdraw() should fail with Out of Gas");
        assertEq(denial.owner().balance, ownerBalanceBefore, "Owner should NOT receive any ETH");
        assertEq(denial.contractBalance(), initialDeposit, "Denial balance should remain untouched");
        console2.log("Local PoC Success: withdraw() with 1,000,000 gas failed (OOG)!");
    }
}
