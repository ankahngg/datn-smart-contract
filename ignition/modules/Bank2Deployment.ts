import { buildModule } from "@nomicfoundation/hardhat-ignition/modules";
import MockOracleDeployer from "./MockOracleDeployer.js";
import USDCModule from "./MockUSDCDeployment.js";
import MockNFTModule from "./MockNFTDeployment.js";
const Bank2Module = buildModule("BankModule", (m) => {
    const {oracle} = m.useModule(MockOracleDeployer);
    const {usdc} = m.useModule(USDCModule);
    const {mockNFT} = m.useModule(MockNFTModule);

    const bank = m.contract("Bank2", [oracle,usdc]);
    
    return { bank };
});

export default Bank2Module;
