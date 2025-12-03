export async function mintMockUSDC(usdc: any, to: `0x${string}`, amount: bigint, publicClient: any) {
    console.log(`Minting ${amount} USDC to ${to}...`);
    const mintTx = await usdc.write.mint([to, amount]);
    await publicClient.waitForTransactionReceipt({ hash: mintTx });
    return mintTx;
}