// ignition/modules/DeployAll.ts

import { buildModule } from "@nomicfoundation/hardhat-ignition/modules";

import BankModule from "./BankDeployment.js";
import MockUSDCModule from "./MockUSDCDeployment.js";

export default buildModule("DeployAll", (m) => {
   m.useModule(BankModule);
    m.useModule(MockUSDCModule);
    return {

    };
});