import { buildModule } from "@nomicfoundation/hardhat-ignition/modules";

const BankModule = buildModule("BankModule", (m) => {
  // deploy Bank contract
  const bank = m.contract("Bank");

  return { bank };
});

export default BankModule;
