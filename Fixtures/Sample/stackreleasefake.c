// A library that exports the runtime's spelling: its swift_initStackObject
// is not libswiftCore's, so a release of its result proves no stack object.
void *swift_initStackObject(void *metadata, void *buffer) { (void)metadata; return buffer; }
