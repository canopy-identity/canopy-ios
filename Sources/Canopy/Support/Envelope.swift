import Foundation

/// The API's answer for one record: `{ "data": … }`.
struct DataEnvelope<Value: Decodable & Sendable>: Decodable, Sendable {
  let data: Value
}

/// The API's answer for an unpaginated list: `{ "items": [ … ] }`.
struct ItemsEnvelope<Item: Decodable & Sendable>: Decodable, Sendable {
  let items: [Item]
}

/// The API's answer for one page of a list: `{ "items": [ … ], "pagination": { … } }`.
struct PageEnvelope<Item: Decodable & Sendable>: Decodable, Sendable {
  let items: [Item]
  let pagination: PageInfo
}
