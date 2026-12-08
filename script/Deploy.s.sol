// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {NameRegistry} from "../src/NameRegistry.sol";
import {PayeeProof} from "../src/PayeeProof.sol";

/// @notice Deploys NameRegistry + PayeeProof wired to the real tUSD8.
///         Run: forge script script/Deploy.s.sol --rpc-url $RPC_URL \
///              --broadcast --legacy --private-key $DEPLOYER_KEY
contract Deploy is Script {
    address constant TUSD8 = 0x456569838f1d43009A91ebA4263147Afd7233483;

    function run() external {
        vm.startBroadcast();
        NameRegistry registry = new NameRegistry();
        PayeeProof proof = new PayeeProof(TUSD8, address(registry));
        vm.stopBroadcast();

        console.log("NameRegistry:", address(registry));
        console.log("PayeeProof:  ", address(proof));
        console.log("Token (tUSD8):", TUSD8);
    }
}
