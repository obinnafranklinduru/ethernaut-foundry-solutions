// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console2} from "forge-std/Script.sol";
import {IMagicNum, ISolver} from "../src/interfaces/IMagicNum.sol";

contract MagicNumberScript is Script {
    // Creation bytecode (19 bytes) -> deploys 10-byte runtime bytecode: 602a60005260206000f3
    bytes private constant SOLVER_INITCODE = hex"69602a60005260206000f3600052600a6016f3";

    function run() external {
        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address instance = vm.envAddress("INSTANCE_ADDRESS");

        IMagicNum target = IMagicNum(instance);

        console2.log("--- MagicNumber Exploit ---");
        console2.log("Target Instance:", instance);
        console2.log("Solver Before  :", target.solver());

        vm.startBroadcast(privateKey);

        // 1. Deploy the raw 10-byte solver contract via CREATE
        bytes memory initcode = SOLVER_INITCODE;
        address solver;
        assembly {
            solver := create(0, add(initcode, 0x20), mload(initcode))
        }
        require(solver != address(0), "Failed to deploy solver");

        // 2. Register solver on the MagicNum instance
        target.setSolver(solver);

        vm.stopBroadcast();

        uint256 codeSize = solver.code.length;
        uint256 answer = ISolver(solver).whatIsTheMeaningOfLife();

        console2.log("Deployed Solver:", solver);
        console2.log("Runtime Bytes  :", codeSize);
        console2.log("Returned Value :", answer);

        require(codeSize <= 10, "Exploit failed: runtime bytecode > 10 bytes");
        require(answer == 42, "Exploit failed: solver did not return 42");
        require(target.solver() == solver, "Exploit failed: solver not set");
        console2.log(">>> SUCCESS! 10-byte solver deployed and registered! Submit instance in Ethernaut. <<<");
    }
}
