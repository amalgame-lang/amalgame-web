/*
 * Amalgame.Web — Mosaic web framework runtime header.
 * Copyright (c) 2026 Bastien MOUGET
 * Licensed under the Apache License, Version 2.0.
 *
 * v0.1: pure-Amalgame implementation in `facade.am`. This stub
 * exists because the package manifest's [stdlib].header field
 * is currently required by amc's PackageRegistry.LoadFrom.
 *
 * Future v0.x will add C-side helpers here for things that need
 * native code: filesystem watcher integration (DEV mode), worker
 * thread pool, signal handling for graceful shutdown.
 */

#ifndef AMALGAME_WEB_H
#define AMALGAME_WEB_H

#include "_runtime.h"

/* AMM phase 7b prototype (branch feature/amm-proto, not released): the
 * request-lifetime contract. In an AMM prototype build of the reference
 * server (amc tools/amm-proto/amm_contract.h, force-included), the
 * request loop of net-http opens one region per request and makes it the
 * allocation target while framework code that respects the contract runs
 * (request, context, response, router match, headers). Framework code
 * that may keep a value beyond the request (sessions, rate limit, logs,
 * static cache, auth, CSRF, CORS, compression, SSE) and the route handler
 * (application code) run with the region suspended: their allocations go
 * to the GC. Everywhere else these macros compile to nothing. */
#ifndef AMM_FW_SUSPEND
  #define AMM_FW_SUSPEND()  ((void*) 0)
  #define AMM_FW_RESUME(s)  ((void) (s))
#endif

#endif /* AMALGAME_WEB_H */
