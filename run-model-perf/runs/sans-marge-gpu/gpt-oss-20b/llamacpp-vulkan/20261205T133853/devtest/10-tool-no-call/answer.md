**HTTP 409 Conflict**  
The server is refusing to complete the request because it would cause a conflict with the current state of the target resource.  
Typical scenarios include:

* The resource already exists and the client is trying to create a duplicate (e.g., duplicate username or duplicate file name).  
* The request attempts to modify a resource that has changed since the client last fetched it (optimistic concurrency control).  
* Two clients are trying to update the same resource simultaneously and the server cannot determine which change should prevail.

In short, the request is well‑formed but cannot be processed because of a conflict with the existing resource state. The client should resolve the conflict (e.g., fetch the latest resource, adjust the request) before retrying.