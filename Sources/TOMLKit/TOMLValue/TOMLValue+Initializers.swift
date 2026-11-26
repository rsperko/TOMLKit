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

public extension TOMLValue {
	internal init(owning pointer: OpaquePointer) {
		self.init(tomlValuePointer: pointer, owner: .node(pointer))
	}

	init(booleanLiteral value: Bool) {
		self.init(owning: nodeFromBool(value))
	}

	init<I: FixedWidthInteger>(_ value: I) {
		self.init(owning: nodeFromInt(Int64(value)))
	}

	init(integerLiteral value: Int) {
		self.init(owning: nodeFromInt(Int64(value)))
	}

	init(_ value: TOMLInt) {
		self.init(owning: nodeFromInt(Int64(value.value)))
		self.tomlInt = value
	}

	init(floatLiteral value: Double) {
		self.init(owning: nodeFromDouble(value))
	}

	init(stringLiteral value: String) {
		self.init(owning: nodeFromString(value))
	}

	init(_ value: TOMLDate) {
		self.init(owning: nodeFromDate(value.cTOMLDate))
	}

	init(_ value: TOMLTime) {
		self.init(owning: nodeFromTime(value.cTOMLTime))
	}

	init(_ value: TOMLDateTime) {
		self.init(owning: value.withCTOMLDateTime({ nodeFromDateTime($0) }))
	}

	init(_ value: TOMLTable) {
		self.init(tomlValuePointer: value.withPointer { nodeFromTable($0) }, owner: value.owner)
	}

	init(dictionaryLiteral elements: (String, TOMLValue)...) {
		self.init(TOMLTable(Dictionary(uniqueKeysWithValues: elements)))
	}

	init(_ value: TOMLArray) {
		self.init(tomlValuePointer: value.withPointer { nodeFromArray($0) }, owner: value.owner)
	}

	init(arrayLiteral elements: TOMLValue...) {
		self.init(TOMLArray(elements))
	}
}
