import { buildModule } from "@nomicfoundation/hardhat-ignition/modules";

const OracleModule = buildModule("OracleModule", (m) => {
  // deploy Bank contract
  
  const oracle = m.contract("MockOracleDeployer");

  return { oracle };
});

export default OracleModule;
