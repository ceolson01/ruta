// RutaFeatures: Ruta's use cases.
//
// This module turns a `RutaCommand` into window moves. It depends only on
// RutaCore: it reads and moves windows through the ports (`WindowProviding`,
// `WindowMoving`, `ScreenProviding`, `SystemEventSource`), so every use case
// runs in tests against in-memory fakes.
//
// Types here are main-actor isolated by default (see Package.swift): they hold
// state that SwiftUI observes. Slow Accessibility calls happen behind the async
// ports, off the main thread.
//
// Wave 2 adds CommandDispatcher, ScopeResolver, UndoHistory, CycleTracker and
// MarkedWindows.
