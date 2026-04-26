@echo off
set NUM_BLOCKS=%1

if "%NUM_BLOCKS%"=="" (
  echo Please provide number of blocks
  exit /b 1
)

set NUM_BLOCKS=%NUM_BLOCKS%&& npx hardhat run scripts/mineBlocks.ts --network localhost