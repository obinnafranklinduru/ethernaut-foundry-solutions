// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IDenial {
    function partner() external view returns (address);
    function owner() external view returns (address);
    function setWithdrawPartner(address _partner) external;
    function withdraw() external;
    function contractBalance() external view returns (uint256);
}
