import Foundation
@testable import LexiContextCore

struct MockSemanticNeighborProvider: WordSemanticNeighborProvider {
  let map: [String: [(word: String, distance: Double)]]
  func neighbors(for normalizedWord: String, maxCount: Int) -> [(word: String, distance: Double)] {
    Array((map[normalizedWord.lowercased()] ?? []).prefix(maxCount))
  }
}

final class MockDeepSeekURLProtocol: URLProtocol, @unchecked Sendable {
  nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let handler = Self.handler else {
      client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
      return
    }
    do {
      let (response, data) = try handler(request)
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: data)
      client?.urlProtocolDidFinishLoading(self)
    } catch {
      client?.urlProtocol(self, didFailWithError: error)
    }
  }

  override func stopLoading() {}
}

func makeMockDeepSeekSession() -> URLSession {
  let config = URLSessionConfiguration.ephemeral
  config.protocolClasses = [MockDeepSeekURLProtocol.self]
  return URLSession(configuration: config)
}
