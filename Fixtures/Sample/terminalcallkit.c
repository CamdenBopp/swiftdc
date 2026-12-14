// Functions spelled like the Swift runtime's no-return entry points that
// do return. A caller bound to this library (libTerminalCallShadow) proves
// nothing about what follows its call.
void swift_errorInMain(void *error) {}
void swift_deletedMethodError(void) {}
void swift_deallocObject(void *object, unsigned long size, unsigned long alignMask) {}
