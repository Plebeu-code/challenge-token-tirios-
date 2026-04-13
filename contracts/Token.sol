// SPDX-License-Identifier: MIT
pragma solidity 0.7.0;

import "./IERC20.sol";
import "./IMintableToken.sol";
import "./IDividends.sol";
import "./SafeMath.sol";

/**
 * @title Token
 * @dev Mintable ERC-20 token backed 1:1 by ETH with proportional dividend distribution.
 *
 * Architecture decisions:
 *   - Holder list uses swap-and-pop (O(1) add/remove) so recordDividend iterates
 *     only over addresses with a non-zero balance, minimising gas cost.
 *   - Dividends accrue to addresses, not to token positions. They persist across
 *     transfers and burns, matching the spec requirement.
 *   - All functions that send ETH follow the Checks-Effects-Interactions pattern
 *     to prevent reentrancy exploits.
 */
contract Token is IERC20, IMintableToken, IDividends {
  // ------------------------------------------ //
  // ----- BEGIN: DO NOT EDIT THIS SECTION ---- //
  // ------------------------------------------ //
  using SafeMath for uint256;
  uint256 public totalSupply;
  uint256 public decimals = 18;
  string public name = "Test token";
  string public symbol = "TEST";
  mapping (address => uint256) public balanceOf;
  // ------------------------------------------ //
  // ----- END: DO NOT EDIT THIS SECTION ------ //
  // ------------------------------------------ //

  // ERC-20 standard events (EIP-20 compliance)
  event Transfer(address indexed from, address indexed to, uint256 value);
  event Approval(address indexed owner, address indexed spender, uint256 value);

  // ERC-20 allowances: owner => spender => amount
  mapping (address => mapping (address => uint256)) private _allowances;

  // Holder tracking — array + 1-based index map for O(1) swap-and-pop removal
  address[] private _holders;
  mapping (address => uint256) private _holderIndex; // 0 = not tracked

  // Dividends accrue per-address, independent of future balance changes
  mapping (address => uint256) private _pendingDividends;

  // =====================================================================
  //  Internal: holder list management — O(1) add / O(1) remove
  // =====================================================================

  function _addHolder(address account) internal {
    if (_holderIndex[account] == 0) {
      _holders.push(account);
      _holderIndex[account] = _holders.length; // 1-based
    }
  }

  function _removeHolderIfZero(address account) internal {
    if (balanceOf[account] == 0 && _holderIndex[account] != 0) {
      uint256 idx     = _holderIndex[account] - 1; // convert to 0-based
      uint256 lastIdx = _holders.length - 1;

      if (idx != lastIdx) {
        address lastAddr     = _holders[lastIdx];
        _holders[idx]        = lastAddr;
        _holderIndex[lastAddr] = idx + 1;           // update 1-based index
      }

      _holders.pop();
      delete _holderIndex[account];
    }
  }

  // =====================================================================
  //  Internal: transfer core — updates balances + holder tracking
  // =====================================================================

  function _transfer(address from, address to, uint256 value) internal {
    require(balanceOf[from] >= value, "Insufficient balance");

    balanceOf[from] = balanceOf[from].sub(value);
    balanceOf[to]   = balanceOf[to].add(value);

    if (value > 0) {
      _addHolder(to);
      _removeHolderIfZero(from);
    }

    emit Transfer(from, to, value);
  }

  // =====================================================================
  //  IERC20
  // =====================================================================

  function allowance(address owner, address spender) external view override returns (uint256) {
    return _allowances[owner][spender];
  }

  function transfer(address to, uint256 value) external override returns (bool) {
    _transfer(msg.sender, to, value);
    return true;
  }

  function approve(address spender, uint256 value) external override returns (bool) {
    _allowances[msg.sender][spender] = value;
    emit Approval(msg.sender, spender, value);
    return true;
  }

  function transferFrom(address from, address to, uint256 value) external override returns (bool) {
    require(_allowances[from][msg.sender] >= value, "Insufficient allowance");
    _allowances[from][msg.sender] = _allowances[from][msg.sender].sub(value);
    _transfer(from, to, value);
    return true;
  }

  // =====================================================================
  //  IMintableToken
  // =====================================================================

  function mint() external payable override {
    require(msg.value > 0, "Must send ETH to mint");

    balanceOf[msg.sender] = balanceOf[msg.sender].add(msg.value);
    totalSupply            = totalSupply.add(msg.value);
    _addHolder(msg.sender);

    emit Transfer(address(0), msg.sender, msg.value);
  }

  /// @dev Burns caller's entire token balance and sends equivalent ETH to `dest`.
  function burn(address payable dest) external override {
    uint256 amount = balanceOf[msg.sender];

    // --- Effects (state changes BEFORE external call) ---
    balanceOf[msg.sender] = 0;
    totalSupply            = totalSupply.sub(amount);
    _removeHolderIfZero(msg.sender);

    emit Transfer(msg.sender, address(0), amount);

    // --- Interaction ---
    dest.transfer(amount);
  }

  // =====================================================================
  //  IDividends
  // =====================================================================

  function getNumTokenHolders() external view override returns (uint256) {
    return _holders.length;
  }

  /// @dev Returns the holder address at the given 1-based index, or address(0) if out of bounds.
  function getTokenHolder(uint256 index) external view override returns (address) {
    if (index == 0 || index > _holders.length) {
      return address(0);
    }
    return _holders[index - 1];
  }

  /// @dev Distributes msg.value proportionally among all current holders.
  ///      Uses cached length and supply to reduce SLOAD gas cost in the loop.
  function recordDividend() external payable override {
    require(msg.value > 0, "Must send ETH as dividend");
    require(_holders.length > 0, "No token holders");

    uint256 dividend = msg.value;
    uint256 supply   = totalSupply;
    uint256 len      = _holders.length; // cache to avoid repeated SLOAD

    for (uint256 i = 0; i < len; ++i) {
      address holder = _holders[i];
      uint256 share  = dividend.mul(balanceOf[holder]).div(supply);
      _pendingDividends[holder] = _pendingDividends[holder].add(share);
    }
  }

  function getWithdrawableDividend(address payee) external view override returns (uint256) {
    return _pendingDividends[payee];
  }

  /// @dev Withdraws all accrued dividends to `dest`. Follows CEI pattern.
  function withdrawDividend(address payable dest) external override {
    uint256 amount = _pendingDividends[msg.sender];

    // --- Effects ---
    _pendingDividends[msg.sender] = 0;

    // --- Interaction ---
    if (amount > 0) {
      dest.transfer(amount);
    }
  }
}
