// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IMagicNum {
    function solver() external view returns (address);
    function setSolver(address _solver) external;
}

interface ISolver {
    function whatIsTheMeaningOfLife() external view returns (uint256);
}
