import { getAddress, parseEther } from "viem";
import { artifacts, deployScript } from "../rocketh/deploy.js";

/**
 * Deploys "Balloons" and "DEX".
 *
 * On localhost, the deployer is a test account that is already funded.
 *
 * To deploy to a live network (e.g. `yarn deploy --network sepolia`), create a deployer account
 * with `yarn generate`, fund it, and check its balance with `yarn account`.
 */
export default deployScript(
  async ({ deploy, execute, namedAccounts, network }) => {
    const { deployer } = namedAccounts;

    const balloons = await deploy("Balloons", {
      account: deployer,
      artifact: artifacts.Balloons,
      args: [],
    });

    const dex = await deploy("DEX", {
      account: deployer,
      artifact: artifacts.DEX,
      args: [balloons.address],
    });

    const local = Number(network.chain.id) === 31337;
    const amount = parseEther(local ? "5" : "0.005");
    if (dex.newlyDeployed) {
      await execute(balloons, { functionName: "approve", args: [dex.address, amount], account: deployer });
      await execute(dex, { functionName: "init", args: [amount], value: amount, account: deployer });
    }

    const recipient = process.env.DEX_WALLET || (local ? "0x70997970C51812dc3A010C7d01b50e0d17dc79C8" : "");
    if (balloons.newlyDeployed && recipient) {
      await execute(balloons, {
        functionName: "transfer",
        args: [getAddress(recipient), parseEther("10")],
        account: deployer,
      });
    }
  },
  { tags: ["Balloons", "DEX"] },
);