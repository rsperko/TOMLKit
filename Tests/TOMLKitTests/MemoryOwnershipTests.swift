import CTOMLTestSupport
import Foundation
import TOMLKit
import XCTest

private struct Server: Codable, Equatable {
	var host: String
	var port: Int
	var enabled: Bool
	var weight: Double
	var tags: [String]
}

private struct Document: Codable, Equatable {
	var title: String
	var owner: Owner
	var servers: [Server]
	var limits: [String: Int]
	var matrix: [[Int]]

	struct Owner: Codable, Equatable {
		var name: String
		var since: TOMLDate
		var updated: TOMLDateTime
	}
}

private func makeDocumentTOML() -> String {
	var toml = """
	title = "Ownership"
	matrix = [[1, 2, 3], [4, 5, 6]]

	[owner]
	name = "Someone"
	since = 2021-03-04
	updated = 2022-05-06T07:08:09-05:00

	[limits]
	cpu = 4
	memory = 8192

	"""
	for i in 0..<20 {
		toml += """

		[[servers]]
		host = "host-\(i).example.com"
		port = \(8000 + i)
		enabled = \(i % 2 == 0)
		weight = \(Double(i) / 3)
		tags = ["alpha", "beta", "gamma-\(i)"]

		"""
	}
	return toml
}

private func liveNodes() -> Int64 { ctomlTestLiveNodeCount() }

final class MemoryOwnershipTests: XCTestCase {
	private func exerciseEverything(_ toml: String) throws {
		let table = try TOMLTable(string: toml)
		let decoded = try TOMLDecoder().decode(Document.self, from: table)
		XCTAssertEqual(decoded.servers.count, 20)
		XCTAssertEqual(try TOMLDecoder().decode(Document.self, from: toml), decoded)

		let encoded: TOMLTable = try TOMLEncoder().encode(decoded)
		let encodedString: String = try TOMLEncoder().encode(decoded)
		XCTAssertEqual(try TOMLDecoder().decode(Document.self, from: encodedString), decoded)
		XCTAssertEqual(try TOMLDecoder().decode(Document.self, from: encoded), decoded)

		XCTAssertEqual(table["title"]?.string, "Ownership")
		XCTAssertEqual(table["owner"]?["name"]?.string, "Someone")
		XCTAssertEqual(table["owner"]?.table?["since"]?.date, TOMLDate(year: 2021, month: 3, day: 4))
		XCTAssertEqual(table["owner"]?["updated"]?.dateTime?.offset, TOMLTimeOffset(hours: -5, minutes: 0))
		XCTAssertEqual(table["servers"]?.array?[3]["port"]?.int, 8003)
		XCTAssertEqual(table["servers"]?[2]?["weight"]?.double, 2.0 / 3)
		XCTAssertEqual(table["servers"]?[0]?["enabled"]?.bool, true)

		table["added"] = "value"
		table["nested"] = TOMLTable(["a": 1, "b": TOMLArray([1, "two", 3.0])])
		table["list"] = TOMLArray([TOMLTable(["x": 1]), TOMLDate(year: 2020, month: 1, day: 1)])
		table.insert(TOMLInt(0o755, options: .formatAsOctal), at: "octal")
		table["limits"]?.table?["disk"] = 100
		XCTAssertEqual(table.remove(at: "added")?.string, "value")
		let array = table["servers"]!.array!
		array.append(TOMLTable(["host": "extra"]))
		array[0] = TOMLTable(["host": "replaced"])
		_ = array.remove(at: 1)
		_ = TOMLValue(dictionaryLiteral: ("k", 1))
		_ = TOMLValue(arrayLiteral: 1, 2)
		_ = try TOMLTable(decoded)

		var visited = 0
		for (key, value) in table {
			visited += key.isEmpty ? 0 : 1
			_ = value.debugDescription
		}
		XCTAssertEqual(visited, table.keys.count)
		XCTAssertEqual(table.values.count, table.count)
		for value in array { _ = value.type }

		XCTAssertFalse(table.convert(to: .toml).isEmpty)
		XCTAssertFalse(table.convert(to: .json).isEmpty)
		XCTAssertFalse(table.convert(to: .yaml).isEmpty)
		XCTAssertFalse(array.debugDescription.isEmpty)
		_ = TOMLDateTime(date: TOMLDate(year: 2022, month: 1, day: 2), time: TOMLTime(hour: 1, minute: 2, second: 3, nanoSecond: 0), offset: TOMLTimeOffset(offset: 60)).debugDescription
		XCTAssertThrowsError(try TOMLTable(string: "a = = 1"))
	}

	func testRepeatedUseReturnsLiveNodeCountToStart() throws {
		let toml = makeDocumentTOML()
		let before = liveNodes()
		for _ in 0..<50 {
			try autoreleasepool { try self.exerciseEverything(toml) }
		}
		XCTAssertEqual(liveNodes(), before)
	}

	func testChildTableOutlivesItsParsedRoot() throws {
		let before = liveNodes()
		var child: TOMLTable? = try {
			let root = try TOMLTable(string: "[outer]\nname = \"kept\"\nlist = [1, 2]\n")
			return root["outer"]!.table!
		}()
		var element: TOMLValueConvertible? = try {
			let root = try TOMLTable(string: "values = [\"first\"]\n")
			return root["values"]!.array![0]
		}()
		XCTAssertEqual(child?["name"]?.string, "kept")
		XCTAssertEqual(child?["list"]?[1]?.int, 2)
		XCTAssertEqual(element?.string, "first")
		XCTAssertEqual(liveNodes(), before + 2)
		child = nil
		element = nil
		XCTAssertEqual(liveNodes(), before)
	}

	func testChainedTemporariesStayValidUntilTheCallReturns() throws {
		let toml = "title = \"chained\"\n[limits]\ncpu = 4\n[outer]\ninner = { name = \"deep\" }\nlist = [10, 20]\n"
		let before = liveNodes()
		for i in 0..<200 {
			let table = try TOMLTable(string: toml)
			table["k"] = "value-\(i)"
			table["n"] = i
			table["t"] = TOMLTable(["x": TOMLArray([1, "two", TOMLTable(["y": i])])])
			table["limits"]?.table?["disk"] = 100
			table.insert(TOMLArray([TOMLDate(year: 2020, month: 1, day: 1)]), at: "dates")
			let array = table["outer"]!.array ?? TOMLArray()
			array.append(TOMLTable(["host": "extra-\(i)"]))
			array.insert("first", at: 0)
			array[1] = TOMLTable(["replaced": true])
			XCTAssertEqual(table["k"]?.string, "value-\(i)")
			XCTAssertEqual(table["n"]?.int, i)
			XCTAssertEqual(table["t"]?["x"]?[2]?["y"]?.int, i)
			XCTAssertEqual(table["limits"]?["disk"]?.int, 100)
			XCTAssertEqual(table["dates"]?[0]?.date, TOMLDate(year: 2020, month: 1, day: 1))
			XCTAssertEqual(array[1]["replaced"]?.bool, true)

			XCTAssertTrue(try TOMLTable(string: toml).convert().contains("chained"))
			XCTAssertTrue(try TOMLTable(string: toml).convert(to: .json).contains("deep"))
			XCTAssertEqual(try TOMLTable(string: toml)["outer"]?.table?["inner"]?.table?["name"]?.string, "deep")
			XCTAssertEqual(try TOMLTable(string: toml)["outer"]?["list"]?.array?[1].int, 20)
			XCTAssertEqual(try TOMLTable(string: toml).keys.sorted(), ["limits", "outer", "title"])
			XCTAssertEqual(try TOMLTable(string: toml).values.count, 3)
			XCTAssertEqual(try TOMLTable(string: toml).count, 3)
			XCTAssertEqual(try TOMLTable(string: toml), try TOMLTable(string: toml))
			XCTAssertEqual(TOMLArray([1, 2]), TOMLArray([1, 2]))
			XCTAssertEqual(["a": i].table?["a"]?.int, i)
			XCTAssertEqual([i, i + 1].array?[1].int, i + 1)
			XCTAssertEqual(i.int, i)
			XCTAssertEqual("s-\(i)".string, "s-\(i)")
			XCTAssertEqual(TOMLTable(["k": "v"])["k"]?.string, "v")
			XCTAssertEqual(TOMLArray(["e"])[0].string, "e")
			XCTAssertEqual(try TOMLTable(string: toml).remove(at: "title")?.string, "chained")
		}
		XCTAssertEqual(liveNodes(), before)
	}
}
