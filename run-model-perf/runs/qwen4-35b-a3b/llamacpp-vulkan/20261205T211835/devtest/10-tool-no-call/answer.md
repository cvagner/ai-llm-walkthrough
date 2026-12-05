HTTP status code **409** means **Conflict**.

It indicates the request couldn't be completed because it conflicts with the current state of the server. Common situations:

- **Duplicate resource creation** — e.g., trying to create a user with a username or email that already exists.
- **Version conflicts** — e.g., optimistic concurrency control, where you try to update a resource based on a stale version (two clients editing the same record).
- **State conflicts** — e.g., trying to delete something that still has dependencies, or performing an operation on a resource in an incompatible state.

Key distinction from its neighbors:
- **400 Bad Request** — the request itself is malformed/unreadable.
- **409 Conflict** — the request is well-formed, but clashes with the server's *current state* (and is potentially resolvable, e.g., by retrying with updated data or choosing a different value).
- **422 Unprocessable Content** — semantically invalid even though syntax is fine (common in API design).

Per RFC 9110, a 409 response may include a description of the conflict in the body to help the client resolve it.