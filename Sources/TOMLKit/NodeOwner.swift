// Copyright (c) 2024 Jeff Lebrun
//
//  Licensed under the MIT License.
//
//  The full text of the license can be found in the file named LICENSE.

#if canImport(Darwin)
	import Darwin.C
#elseif canImport(Glibc)
	import Glibc
#elseif canImport(ucrt)
	import ucrt
#else
	#error("Unsupported Platform")
#endif

import CTOML

/// Owns a heap-allocated toml++ node tree and deletes it when the last wrapper referring into the tree is released.
///
/// Every ``TOMLTable``, ``TOMLArray`` and ``TOMLValue`` holds the owner of the tree its pointer lives in, so a child
/// obtained from a parent keeps the whole tree alive even after the parent wrapper is gone.
final class NodeOwner {
	enum Kind {
		case table
		case array
		case node
	}

	private let pointer: OpaquePointer
	private let kind: Kind

	private init(_ pointer: OpaquePointer, kind: Kind) {
		self.pointer = pointer
		self.kind = kind
	}

	static func table(_ pointer: OpaquePointer) -> NodeOwner { NodeOwner(pointer, kind: .table) }
	static func array(_ pointer: OpaquePointer) -> NodeOwner { NodeOwner(pointer, kind: .array) }
	static func node(_ pointer: OpaquePointer) -> NodeOwner { NodeOwner(pointer, kind: .node) }

	deinit {
		switch self.kind {
			case .table: tableDelete(self.pointer)
			case .array: arrayDelete(self.pointer)
			case .node: nodeDelete(self.pointer)
		}
	}
}

func takeCString(_ pointer: UnsafePointer<CChar>) -> String {
	defer { free(UnsafeMutablePointer(mutating: pointer)) }
	return String(cString: pointer)
}

func takeMalloced<T, R>(_ pointer: UnsafePointer<T>, _ body: (T) -> R) -> R {
	defer { free(UnsafeMutableRawPointer(mutating: pointer)) }
	return body(pointer.pointee)
}
