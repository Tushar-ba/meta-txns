// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

contract Counter {
    uint public x;
    address public trustedForwarder;

    constructor(address _trustedForwarder) {
        trustedForwarder = _trustedForwarder;
    }

    event Increment(uint by, address indexed from);

    function inc() public {
        address actualUser = _msgSender();
        x++;
        emit Increment(1, actualUser);
    }

    function _msgSender() internal view returns (address) {
        if (msg.sender == trustedForwarder) {
            address signer;
            assembly {
                signer := shr(96, calldataload(sub(calldatasize(), 20)))
            }
            return signer;
        } else {
            return msg.sender;
        }
    }
}
