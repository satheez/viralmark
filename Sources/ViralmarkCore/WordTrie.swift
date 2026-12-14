import Foundation

/// A compact trie of words with their counts, stored in flat arrays so that 60,000+ words take a
/// few megabytes. Keys are Unicode scalars of the word's *key* (lower case for English, the word
/// itself for Tamil); each word also keeps its display spelling ("London", "I'm").
public final class WordTrie {
    // Node arrays. Node 0 is the root.
    private var scalar: [UInt32] = [0]
    private var firstChild: [Int32] = [-1]
    private var nextSibling: [Int32] = [-1]
    private var wordAt: [Int32] = [-1]
    /// Highest word count anywhere under this node, used to find the best completions quickly.
    private var bestUnder: [UInt32] = [0]

    public private(set) var words: [String] = []
    public private(set) var counts: [UInt32] = []
    private var indexByKey: [String: Int] = [:]

    public let lowercasesKeys: Bool

    public init(lowercasesKeys: Bool) {
        self.lowercasesKeys = lowercasesKeys
    }

    public var count: Int { words.count }

    public func key(for text: String) -> String {
        lowercasesKeys ? text.lowercased() : text
    }

    /// Adds a word, or raises its count if it is already there.
    public func insert(_ word: String, count: UInt32) {
        let key = key(for: word)
        if let existing = indexByKey[key] {
            counts[existing] = max(counts[existing], count)
            raiseBest(along: key, to: counts[existing])
            return
        }
        let index = words.count
        words.append(word)
        counts.append(count)
        indexByKey[key] = index

        var node: Int32 = 0
        bestUnder[0] = max(bestUnder[0], count)
        for s in key.unicodeScalars {
            node = child(of: node, s.value, create: true)
            bestUnder[Int(node)] = max(bestUnder[Int(node)], count)
        }
        wordAt[Int(node)] = Int32(index)
    }

    private func raiseBest(along key: String, to count: UInt32) {
        var node: Int32 = 0
        bestUnder[0] = max(bestUnder[0], count)
        for s in key.unicodeScalars {
            node = child(of: node, s.value, create: false)
            if node < 0 { return }
            bestUnder[Int(node)] = max(bestUnder[Int(node)], count)
        }
    }

    @discardableResult
    private func child(of node: Int32, _ value: UInt32, create: Bool) -> Int32 {
        var c = firstChild[Int(node)]
        var last: Int32 = -1
        while c >= 0 {
            if scalar[Int(c)] == value { return c }
            last = c
            c = nextSibling[Int(c)]
        }
        guard create else { return -1 }
        let new = Int32(scalar.count)
        scalar.append(value)
        firstChild.append(-1)
        nextSibling.append(-1)
        wordAt.append(-1)
        bestUnder.append(0)
        if last >= 0 {
            nextSibling[Int(last)] = new
        } else {
            firstChild[Int(node)] = new
        }
        return new
    }

    // MARK: Lookups

    /// The index of a word whose key matches exactly, or nil.
    public func index(of text: String) -> Int? {
        indexByKey[key(for: text)]
    }

    public func contains(_ text: String) -> Bool { index(of: text) != nil }

    public func count(of text: String) -> UInt32 {
        index(of: text).map { counts[$0] } ?? 0
    }

    /// The node reached by following `key` (already a key, not display text), or nil.
    public func node(for key: String, from start: Int32 = 0) -> Int32? {
        var node = start
        for s in key.unicodeScalars {
            node = child(of: node, s.value, create: false)
            if node < 0 { return nil }
        }
        return node
    }

    /// Follows one scalar from a node.
    public func step(_ node: Int32, _ value: UInt32) -> Int32? {
        let c = child(of: node, value, create: false)
        return c < 0 ? nil : c
    }

    /// The word that ends exactly at this node, if any.
    public func word(at node: Int32) -> Int? {
        let w = wordAt[Int(node)]
        return w < 0 ? nil : Int(w)
    }

    /// The `limit` most frequent words under a node (including a word ending at the node),
    /// best first. Uses `bestUnder` to visit only promising branches.
    public func best(under start: Int32, limit: Int) -> [Int] {
        guard limit > 0 else { return [] }
        var results: [Int] = []
        // Max-heap of nodes by bestUnder, implemented on a small array.
        var heap: [(UInt32, Int32)] = [(bestUnder[Int(start)], start)]
        var emitted = Set<Int32>()
        func push(_ item: (UInt32, Int32)) {
            heap.append(item)
            var i = heap.count - 1
            while i > 0 {
                let p = (i - 1) / 2
                if heap[p].0 >= heap[i].0 { break }
                heap.swapAt(p, i)
                i = p
            }
        }
        func pop() -> (UInt32, Int32) {
            let top = heap[0]
            let last = heap.removeLast()
            if !heap.isEmpty {
                heap[0] = last
                var i = 0
                while true {
                    let l = 2 * i + 1, r = l + 1
                    var m = i
                    if l < heap.count && heap[l].0 > heap[m].0 { m = l }
                    if r < heap.count && heap[r].0 > heap[m].0 { m = r }
                    if m == i { break }
                    heap.swapAt(i, m)
                    i = m
                }
            }
            return top
        }
        // Entries with a negative node id stand for "the word at node -(id+1)".
        while !heap.isEmpty && results.count < limit {
            let (_, item) = pop()
            if item < 0 {
                let node = -(item + 1)
                if let w = word(at: node), !emitted.contains(node) {
                    emitted.insert(node)
                    results.append(w)
                }
                continue
            }
            if let w = word(at: item) {
                push((counts[w], -(item + 1)))
            }
            var c = firstChild[Int(item)]
            while c >= 0 {
                push((bestUnder[Int(c)], c))
                c = nextSibling[Int(c)]
            }
        }
        return results
    }

    // MARK: Fuzzy search

    /// Costs for the fuzzy search. All costs are in "edits"; 1.0 is one ordinary typo.
    public struct EditCosts {
        /// Cost of the word having `expected` where the user typed `typed`.
        public var substitute: (_ typed: UInt32, _ expected: UInt32) -> Double
        /// Cost of a character in the word that the user did not type, given the character before it.
        public var missing: (_ expected: UInt32, _ previous: UInt32?) -> Double
        /// Cost of a typed character that is not in the word.
        public var extra: (_ typed: UInt32) -> Double
        /// Cost of two neighbouring characters typed the wrong way round.
        public var swap: Double

        public init(substitute: @escaping (UInt32, UInt32) -> Double = { $0 == $1 ? 0 : 1 },
                    missing: @escaping (UInt32, UInt32?) -> Double = { _, _ in 1 },
                    extra: @escaping (UInt32) -> Double = { _ in 1 },
                    swap: Double = 1) {
            self.substitute = substitute
            self.missing = missing
            self.extra = extra
            self.swap = swap
        }
    }

    /// Words whose key is within `maxCost` of `typedKey`, with the cost of the cheapest way to get
    /// there (Damerau-Levenshtein with weighted edits).
    public func search(near typedKey: String, maxCost: Double, costs: EditCosts) -> [(index: Int, cost: Double)] {
        let typed = typedKey.unicodeScalars.map(\.value)
        let n = typed.count
        var first = [Double](repeating: 0, count: n + 1)
        for j in stride(from: 1, through: n, by: 1) { first[j] = first[j - 1] + costs.extra(typed[j - 1]) }
        var found: [Int: Double] = [:]

        func visit(_ node: Int32, _ ch: UInt32, _ prevCh: UInt32?, _ row: [Double], _ prevRow: [Double]?) {
            var cur = [Double](repeating: 0, count: n + 1)
            cur[0] = row[0] + costs.missing(ch, prevCh)
            var rowMin = cur[0]
            if n > 0 {
                for j in 1...n {
                    let t = typed[j - 1]
                    var cost = min(cur[j - 1] + costs.extra(t),
                                   row[j] + costs.missing(ch, prevCh),
                                   row[j - 1] + costs.substitute(t, ch))
                    if let prevRow, j > 1, let prevCh, t == prevCh, typed[j - 2] == ch {
                        cost = min(cost, prevRow[j - 2] + costs.swap)
                    }
                    cur[j] = cost
                    rowMin = min(rowMin, cost)
                }
            }
            if let w = word(at: node), cur[n] <= maxCost {
                found[w] = min(found[w] ?? .infinity, cur[n])
            }
            guard rowMin <= maxCost else { return }
            var c = firstChild[Int(node)]
            while c >= 0 {
                visit(c, scalar[Int(c)], ch, cur, row)
                c = nextSibling[Int(c)]
            }
        }

        var c = firstChild[0]
        while c >= 0 {
            visit(c, scalar[Int(c)], nil, first, nil)
            c = nextSibling[Int(c)]
        }
        return found.map { (index: $0.key, cost: $0.value) }
    }
}
