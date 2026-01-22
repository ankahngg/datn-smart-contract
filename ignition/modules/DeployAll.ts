// ignition/modules/DeployAll.ts

import { buildModule } from "@nomicfoundation/hardhat-ignition/modules";

import BankModule from "./BankDeployment.js";
import MockUSDCModule from "./MockUSDCDeployment.js";
import MockOracleDeployer from "./MockOracleDeployer.js";

export default buildModule("DeployAll", (m) => {
    m.useModule(MockOracleDeployer);
   m.useModule(BankModule);
    m.useModule(MockUSDCModule);
    return {

    };
});