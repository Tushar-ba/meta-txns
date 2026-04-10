// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

contract EIP712Forwarder {
    bytes32 public DOMAIN_SEPARATOR;

    bytes32 public constant FORWARD_REQUEST_TYPEHASH = keccak256(
        "ForwardRequest(address target,bytes data,uint256 nonce,uint256 deadline)"
    );

    mapping(address => uint256) public nonces;

    struct ForwardRequest {
        address target;
        bytes data;
        uint256 nonce;
        uint256 deadline;
    }

    event MetaTransactionExecuted(address indexed signer, address indexed target, bytes data);

    constructor() {
        uint256 chainId;
        assembly { chainId := chainid() }

        DOMAIN_SEPARATOR = keccak256(
            abi.encode(
                keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
                keccak256(bytes("MinimalForwarder")),
                keccak256(bytes("1")),
                chainId,
                address(this)
            )
        );
    }

    // Single Execution
    function executeMetaTransaction(
        ForwardRequest calldata req,
        bytes calldata signature
    ) external returns (bool) {
        require(block.timestamp <= req.deadline, "Signature expired");

        bytes32 structHash = keccak256(abi.encode(
            FORWARD_REQUEST_TYPEHASH, req.target, keccak256(req.data), req.nonce, req.deadline
        ));

        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
        address signer = recoverSigner(digest, signature);

        require(signer != address(0), "Invalid signature");
        require(req.nonce == nonces[signer], "Invalid nonce");

        nonces[signer]++;

        bytes memory dataWithAppendedAddress = abi.encodePacked(req.data, signer);
        (bool success, ) = req.target.call(dataWithAppendedAddress);
        require(success, "Target execution failed");

        return success;
    }

    // Batched Execution
    function executeBatchMetaTransaction(
        ForwardRequest calldata req,
        bytes calldata signature
    ) external returns (bool) {
        require(block.timestamp <= req.deadline, "Signature expired");

        bytes32 structHash = keccak256(abi.encode(
            FORWARD_REQUEST_TYPEHASH, req.target, keccak256(req.data), req.nonce, req.deadline
        ));

        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
        address signer = recoverSigner(digest, signature);

        require(signer != address(0), "Invalid signature");
        require(req.nonce == nonces[signer], "Invalid nonce");

        nonces[signer]++;

        // Decode the single bytes payload into two arrays
        (address[] memory targets, bytes[] memory calls) = abi.decode(req.data, (address[], bytes[]));
        require(targets.length == calls.length, "Mismatched lengths");

        // Loop through and execute every call
        for (uint i = 0; i < targets.length; i++) {
            bytes memory dataWithAppendedAddress = abi.encodePacked(calls[i], signer);
            (bool success, ) = targets[i].call(dataWithAppendedAddress);
            require(success, "Batch execution failed");
            emit MetaTransactionExecuted(signer, targets[i], calls[i]);
        }

        return true;
    }

    // standard signature recovery
    function recoverSigner(bytes32 digest, bytes memory signature) internal pure returns (address) {
        require(signature.length == 65, "Invalid signature length");
        bytes32 r; bytes32 s; uint8 v;
        assembly {
            r := mload(add(signature, 32))
            s := mload(add(signature, 64))
            v := byte(0, mload(add(signature, 96)))
        }
        return ecrecover(digest, v, r, s);
    }
}
