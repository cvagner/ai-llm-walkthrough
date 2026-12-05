HTTP status code **409 Conflict** means that the request could not be completed because it would create a conflict with the current state of the target resource.  

Typical scenarios where a server returns 409:

- **Duplicate resource creation** – attempting to POST a resource that already exists (e.g., creating a username that’s taken).  
- **Concurrent modification** – updating a document that has been changed by someone else (optimistic locking), so the client’s version no longer matches.  
- **Business‑rule conflict** – the operation would violate a rule that the resource must remain in a consistent state (e.g., canceling a reservation that’s already been cancelled).

In short, 409 signals that the request is syntactically correct but semantically conflicts with the current state of the target resource.