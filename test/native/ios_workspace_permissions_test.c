#include <TargetConditionals.h>
#include <assert.h>
#include <copyfile.h>
#include <errno.h>
#include <sys/acl.h>
#include <sys/xattr.h>

// Exercise the iOS branch on macOS and simulate the device sandbox's
// rejection of both direct ACL writes and ACL copies.
#if TARGET_OS_OSX
#undef TARGET_OS_IOS
#define TARGET_OS_IOS 1
#endif

static int sandbox_copyfile(const char* src, const char* dst, copyfile_state_t state,
                            copyfile_flags_t flags) {
  if (flags & COPYFILE_ACL) {
    errno = EPERM;
    return -1;
  }
  return copyfile(src, dst, state, flags);
}

#define acl_set_file(...) (errno = EPERM, -1)
#define copyfile sandbox_copyfile
#include "workspace_file.c"

int main(int argc, char** argv) {
  assert(argc == 2 && chdir(argv[1]) == 0);
  struct stat info;
  assert(mkdir("stage", 0755) == 0);
  assert(workspace_set_permissions("stage", NULL, 0700) == 0);
  assert(stat("stage", &info) == 0 && (info.st_mode & 0777) == 0700);

  const char* draft = "stage/content";
  assert(close(open(draft, O_CREAT | O_EXCL | O_WRONLY, 0644)) == 0);
  assert(workspace_set_permissions(draft, NULL, 0600) == 0);
  assert(stat(draft, &info) == 0 && (info.st_mode & 0777) == 0600);

  const char* source = "note.md";
  assert(close(open(source, O_CREAT | O_EXCL | O_WRONLY, 0600)) == 0);
  assert(chmod(source, 0755) == 0);
  const char* attr = "org.kelivo.fixture";
  assert(setxattr(source, attr, "x", 1, 0, 0) == 0);
  assert(workspace_set_permissions(draft, source, 0) == 0);
  assert(stat(draft, &info) == 0 && (info.st_mode & 0777) == 0755);
  char value;
  assert(getxattr(draft, attr, &value, 1, 0, 0) == 1 && value == 'x');
  return 0;
}
