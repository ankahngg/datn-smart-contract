// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract MockOracleDeployer {
    function latestRoundData()
        external
        view
        returns (
            uint80,
            int256,
            uint256,
            uint256,
            uint80
        )
    {
        return (1, 1000e8, block.timestamp, block.timestamp, 1);
    }
}
