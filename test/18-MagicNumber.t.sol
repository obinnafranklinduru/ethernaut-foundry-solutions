// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test, console2} from "forge-std/Test.sol";
import {MagicNum} from "../src/18-MagicNumber.sol";
import {ISolver} from "../src/interfaces/IMagicNum.sol";

contract MagicNumberTest is Test {
    MagicNum public magicNum;

    // 19-byte initcode that stores and returns our 10-byte runtime bytecode (602a60005260206000f3)
    bytes public constant SOLVER_INITCODE = hex"69602a60005260206000f3600052600a6016f3";
    bytes public constant EXPECTED_RUNTIME = hex"602a60005260206000f3";

    function setUp() public {
        magicNum = new MagicNum();
    }

    function test_DeployTenByteSolverAndReturn42() public {
        bytes memory initcode = SOLVER_INITCODE;
        address solver;

        assembly {
            solver := create(0, add(initcode, 0x20), mload(initcode))
        }

        require(solver != address(0), "Failed to deploy solver");

        // Register solver in MagicNum
        magicNum.setSolver(solver);
        assertEq(magicNum.solver(), solver, "Solver was not registered");

        // Verify deployed runtime bytecode is exactly 10 bytes and matches our hand-written opcodes
        assertEq(solver.code.length, 10, "Runtime bytecode exceeds 10 bytes");
        assertEq(solver.code, EXPECTED_RUNTIME, "Unexpected runtime bytecode");

        // Verify calling whatIsTheMeaningOfLife() returns 42 (0x2a)
        uint256 answer = ISolver(solver).whatIsTheMeaningOfLife();
        assertEq(answer, 42, "Solver did not return 42");

        console2.log("Local PoC Success: Deployed 10-byte solver at:", solver);
        console2.log("Runtime code length:", solver.code.length);
        console2.log("whatIsTheMeaningOfLife() returned:", answer);
    }
}
