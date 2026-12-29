// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract DEX is ReentrancyGuard {
    using SafeERC20 for IERC20;

    error DexAlreadyInitialized();
    error InvalidEthAmount();
    error InvalidTokenAmount();
    error InsufficientLiquidity();
    error EthTransferFailed();

    IERC20 public immutable token;
    uint256 public totalLiquidity;
    mapping(address => uint256) private liquidity;

    event EthToTokenSwap(address swapper, uint256 tokenOutput, uint256 ethInput);
    event TokenToEthSwap(address swapper, uint256 tokensInput, uint256 ethOutput);
    event LiquidityProvided(address liquidityProvider, uint256 liquidityMinted, uint256 ethInput, uint256 tokensInput);
    event LiquidityRemoved(address liquidityRemover, uint256 liquidityWithdrawn, uint256 tokensOutput, uint256 ethOutput);

    constructor(address tokenAddr) {
        token = IERC20(tokenAddr);
    }

    function init(uint256 tokens) public payable nonReentrant returns (uint256 initialLiquidity) {
        if (totalLiquidity != 0) revert DexAlreadyInitialized();
        if (msg.value == 0) revert InvalidEthAmount();
        if (tokens == 0) revert InvalidTokenAmount();
        initialLiquidity = msg.value;
        totalLiquidity = initialLiquidity;
        liquidity[msg.sender] = initialLiquidity;
        token.safeTransferFrom(msg.sender, address(this), tokens);
        emit LiquidityProvided(msg.sender, initialLiquidity, msg.value, tokens);
    }

    function price(uint256 xInput, uint256 xReserves, uint256 yReserves) public pure returns (uint256 yOutput) {
        uint256 netInput = xInput * 997;
        return (netInput * yReserves) / (xReserves * 1000 + netInput);
    }

    function getLiquidity(address lp) public view returns (uint256 lpLiquidity) {
        return liquidity[lp];
    }

    function ethToToken() public payable nonReentrant returns (uint256 tokenOutput) {
        if (msg.value == 0) revert InvalidEthAmount();
        // The contract balance already includes the incoming ETH.
        tokenOutput = price(msg.value, address(this).balance - msg.value, token.balanceOf(address(this)));
        if (tokenOutput == 0) revert InsufficientLiquidity();
        token.safeTransfer(msg.sender, tokenOutput);
        emit EthToTokenSwap(msg.sender, tokenOutput, msg.value);
    }

    function tokenToEth(uint256 tokenInput) public nonReentrant returns (uint256 ethOutput) {
        if (tokenInput == 0) revert InvalidTokenAmount();
        ethOutput = price(tokenInput, token.balanceOf(address(this)), address(this).balance);
        if (ethOutput == 0) revert InsufficientLiquidity();
        token.safeTransferFrom(msg.sender, address(this), tokenInput);
        _sendEth(ethOutput);
        emit TokenToEthSwap(msg.sender, tokenInput, ethOutput);
    }

    function deposit() public payable nonReentrant returns (uint256 tokensDeposited) {
        if (msg.value == 0) revert InvalidEthAmount();
        uint256 ethReserve = address(this).balance - msg.value;
        if (totalLiquidity == 0) revert InsufficientLiquidity();
        uint256 minted = msg.value * totalLiquidity / ethReserve;
        if (minted == 0) revert InsufficientLiquidity();
        // Round up to cover the pool's token ratio.
        tokensDeposited = msg.value * token.balanceOf(address(this)) / ethReserve + 1;
        liquidity[msg.sender] += minted;
        totalLiquidity += minted;
        token.safeTransferFrom(msg.sender, address(this), tokensDeposited);
        emit LiquidityProvided(msg.sender, minted, msg.value, tokensDeposited);
    }

    function withdraw(uint256 amount) public nonReentrant returns (uint256 ethAmount, uint256 tokenAmount) {
        if (amount == 0 || amount > liquidity[msg.sender]) revert InsufficientLiquidity();
        ethAmount = amount * address(this).balance / totalLiquidity;
        tokenAmount = amount * token.balanceOf(address(this)) / totalLiquidity;
        liquidity[msg.sender] -= amount;
        totalLiquidity -= amount;
        token.safeTransfer(msg.sender, tokenAmount);
        _sendEth(ethAmount);
        emit LiquidityRemoved(msg.sender, amount, tokenAmount, ethAmount);
    }

    function _sendEth(uint256 amount) private {
        (bool sent, ) = payable(msg.sender).call{value: amount}("");
        if (!sent) revert EthTransferFailed();
    }
}
