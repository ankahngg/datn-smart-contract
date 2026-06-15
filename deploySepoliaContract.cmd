@echo off
npx hardhat ignition deploy ignition/modules/Bank2Deployment.ts --network sepolia
npx hardhat ignition deploy ignition/modules/MockNFTDeployment.ts --network sepolia

pause

