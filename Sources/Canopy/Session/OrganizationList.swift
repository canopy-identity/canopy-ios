import Foundation

/// The person's organizations, held by the session: read from the API once and held until the
/// token changes or the person signs out, like a permission answer. One request per 100
/// organizations, never on a timer, and a failure held before it is asked again.
struct OrganizationList {
  /// The most the API returns on one page; the list is read a page at a time.
  static let pageSize = 100

  var state = OrganizationsState.loading
  var reading: Task<[Organization], any Error>?
  var retryAt = Date.distantPast
  var generation = 0
}

private struct OrganizationPage: Decodable {
  let items: [IdentityOrganizationResponse]
  let pagination: PageMeta?
}

extension Session {
  /// The organizations, asking the API only when nothing is held.
  func listOrganizations() async throws -> [Organization] {
    if case .loaded(let organizations) = organizations.state {
      return organizations
    }

    if case .error(let error) = organizations.state, clock.now() < organizations.retryAt {
      throw error
    }

    if let reading = organizations.reading {
      return try await reading.value
    }

    let generation = organizations.generation
    let task = Task { try await readOrganizations(generation: generation) }

    organizations.reading = task

    return try await task.value
  }

  /// Forget what is held: the token changed, or nobody is signed in.
  func clearOrganizations() {
    organizations.generation += 1
    organizations.reading = nil

    if organizations.state != .loading {
      organizations.state = .loading
      emit()
    }
  }

  private func readOrganizations(generation: Int) async throws -> [Organization] {
    do {
      let list = try await readAllOrganizations()

      if generation == organizations.generation {
        organizations.reading = nil
        organizations.state = .loaded(list)
        emit()
      }

      return list
    } catch {
      let failure = canopyError(error)

      if generation == organizations.generation {
        organizations.reading = nil
        organizations.state = .error(failure)
        organizations.retryAt = retryAt(after: failure, now: clock.now())
        emit()
      }

      throw failure
    }
  }

  private func readAllOrganizations() async throws -> [Organization] {
    guard let token = try await accessToken() else {
      return []
    }

    var list: [Organization] = []
    var page = 1

    while true {
      let answer = try await apiRequest(
        OrganizationPage.self,
        path: "/v1/identity/auth/organizations?page=\(page)&take=\(OrganizationList.pageSize)"
          + "&sort_by=name&order=asc",
        token: token,
        method: "GET",
        body: nil
      )

      list += answer.items.map(Organization.init)

      if Double(page) >= (answer.pagination?.pageCount ?? 1) {
        return list
      }

      page += 1
    }
  }
}

extension Organization {
  init(_ response: IdentityOrganizationResponse) {
    self.init(
      id: response.id,
      name: response.name,
      slug: response.slug,
      roles: response.roles.map { Role(id: $0.id, name: $0.name) },
      administers: response.administers,
      portalAccess: response.portalAccess
    )
  }
}
