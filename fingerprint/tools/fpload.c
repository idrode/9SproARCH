// Step 1 test: load the Goodix fingerprint TA (legacy QSEECom app) through
// QTEE's compat app loader (UID 122), as libQSEEComAPI.so does on Android,
// then release it. Op numbers and argument layout come from libQSEEComAPI.so:
//   IQSEEComCompatAppLoader op 0: (in buf appName, in IMemRegion appElf)
//                                 -> out IQSEEComCompat
//   IQSEEComCompatAppLoader op 2 (lookupTA): (in buf appName) -> out u32, out obj
#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include <stdlib.h>
#include "tests_private.h"
#include <qcomtee_object_types.h>

#define COMPAT_APPLOADER_UID 122

int main(int argc, char **argv)
{
	const char *path = argc > 1 ? argv[1] : "goodixfp.mbn";
	const char *name = argc > 2 ? argv[2] : "goodixfp";
	struct qcomtee_object *root, *env, *loader, *mo, *app;
	struct qcomtee_param p[3];
	qcomtee_result_t res;
	FILE *f;
	long size;
	int rc = 1;

	f = fopen(path, "rb");
	if (!f) { perror(path); return 1; }
	fseek(f, 0, SEEK_END); size = ftell(f); rewind(f);

	root = test_get_root();
	if (root == QCOMTEE_OBJECT_NULL) return 1;
	env = test_get_client_env_object(root);
	if (env == QCOMTEE_OBJECT_NULL) return 1;
	loader = test_get_service_object(env, COMPAT_APPLOADER_UID);
	if (loader == QCOMTEE_OBJECT_NULL) return 1;

	if (qcomtee_memory_object_alloc(size, root, &mo)) {
		printf("memory object alloc (%ld bytes) failed\n", size);
		return 1;
	}
	if (fread(qcomtee_memory_object_addr(mo), 1, size, f) != (size_t)size) {
		printf("short read\n");
		return 1;
	}
	fclose(f);

	p[0].attr = QCOMTEE_UBUF_INPUT;
	p[0].ubuf.addr = (void *)name;
	p[0].ubuf.size = strlen(name);
	p[1].attr = QCOMTEE_OBJREF_INPUT;
	p[1].object = mo;
	p[2].attr = QCOMTEE_OBJREF_OUTPUT;
	printf("loading %s (%ld bytes) as \"%s\"...\n", path, size, name);
	if (qcomtee_object_invoke(loader, 0, p, 3, &res)) {
		printf("invoke failed (transport)\n");
		goto out;
	}
	qcomtee_memory_object_release(mo);
	printf("load result: %d\n", res);
	if (res != QCOMTEE_OK)
		goto out;
	app = p[2].object;
	printf("TA LOADED, got IQSEEComCompat object %p\n", (void *)app);

	/* lookupTA should now find it too. */
	uint32_t info = 0;
	p[0].attr = QCOMTEE_UBUF_INPUT;
	p[0].ubuf.addr = (void *)name;
	p[0].ubuf.size = strlen(name);
	p[1].attr = QCOMTEE_UBUF_OUTPUT;
	p[1].ubuf.addr = &info;
	p[1].ubuf.size = sizeof(info);
	p[2].attr = QCOMTEE_OBJREF_OUTPUT;
	if (!qcomtee_object_invoke(loader, 2, p, 3, &res)) {
		printf("lookupTA result: %d info: %u\n", res, info);
		if (res == QCOMTEE_OK)
			qcomtee_object_refs_dec(p[2].object);
	}

	qcomtee_object_refs_dec(app); /* releases (unloads) the TA */
	rc = 0;
out:
	qcomtee_object_refs_dec(loader);
	qcomtee_object_refs_dec(env);
	qcomtee_object_refs_dec(root);
	return rc;
}
