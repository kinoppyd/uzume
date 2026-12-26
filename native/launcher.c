// macOS bridge for the Spinel entry point. Never pass user arguments to a shell.
#include <crt_externs.h>
#include <errno.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <removefile.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

extern const unsigned char uzume_start[], uzume_end[];

extern const unsigned char compat_start[], compat_end[];

static int extract(const char *root, const unsigned char *p, const unsigned char *end) {
  int fd[2], status;
  if (pipe(fd)) return -1;
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  posix_spawn_file_actions_adddup2(&actions, fd[0], STDIN_FILENO);
  posix_spawn_file_actions_addclose(&actions, fd[1]);
  char *args[] = {"/usr/bin/tar", "-xzf", "-", "-C", (char *)root, NULL};
  char *env[] = {"PATH=/usr/bin:/bin", "COPYFILE_DISABLE=1", NULL};
  pid_t pid;
  int error = posix_spawn(&pid, args[0], &actions, NULL, args, env);
  posix_spawn_file_actions_destroy(&actions);
  close(fd[0]);
  if (error) { close(fd[1]); errno=error; return -1; }
  signal(SIGPIPE, SIG_IGN);
  while (p<end) {
    ssize_t n=write(fd[1],p,end-p);
    if (n<0 && errno==EINTR) continue;
    if (n<=0) break;
    p+=n;
  }
  signal(SIGPIPE, SIG_DFL);
  close(fd[1]);
  while (waitpid(pid,&status,0)<0) if (errno!=EINTR) return -1;
  if (p==end && WIFEXITED(status) && WEXITSTATUS(status)==0) return 0;
  errno=EIO;
  return -1;
}

static char root[PATH_MAX];
static int prepared;

static void cleanup(void) {
  if (prepared) removefile(root, NULL, REMOVEFILE_RECURSIVE);
}

// Spinel can use assets and Node directly. execv transfers cleanup to boot.rb.
int uzume_prepare(void) {
  if (prepared) return 0;
  const char *base=getenv("TMPDIR");
  if (!base || *base!='/') base="/tmp";
  if (snprintf(root,sizeof(root),"%s/uzume.XXXXXX",base)>=PATH_MAX-40 || !mkdtemp(root)) {
    perror("uzume: temporary directory"); return 1;
  }
  prepared = 1;
  if (atexit(cleanup) != 0) { cleanup(); return 1; }
  char paths[PATH_MAX+32];
  snprintf(paths, sizeof(paths), "%s/bin:/usr/bin:/bin", root);
  if (extract(root, uzume_start, uzume_end) || setenv("UZUME_RUNTIME", root, 1) || setenv("PATH", paths, 1)) {
    perror("uzume: runtime"); return 1;
  }
  unsetenv("NODE_PATH");
  unsetenv("NODE_OPTIONS");
  return 0;
}

// A preview can acquire compatibility support after the first edit.
// The server still owns its private tree while a child renders one revision.
int uzume_compat(void) {
  static int ready;
  if (ready) return 0;
  const char *strict = getenv("UZUME_REQUIRE_AOT");
  if (strict && !strcmp(strict, "1")) {
    fprintf(stderr, "uzume: CRuby compatibility required (UZUME_REQUIRE_AOT=1)\n");
    return 78;
  }
  char exe[PATH_MAX], self[PATH_MAX], paths[2*PATH_MAX+256];
  uint32_t size=sizeof(exe);
  if (_NSGetExecutablePath(exe,&size) || !realpath(exe,self)) return 1;
  if (uzume_prepare()) return 1;
  snprintf(paths,sizeof(paths),"%s/" RUBY_STDLIB ":%s/" RUBY_STDLIB "/" RUBY_ARCH,root,root);
  if (extract(root, compat_start, compat_end) || setenv("UZUME_EXECUTABLE",self,1) ||
      setenv("RUBYLIB",paths,1)) {
    perror("uzume: compatibility"); return 1;
  }
  unsetenv("RUBYOPT");
  ready = 1;
  return 0;
}

int uzume_run(void) {
  int result = uzume_compat();
  if (result) return result;
  char ruby[PATH_MAX], boot[PATH_MAX];
  snprintf(ruby,sizeof(ruby),"%s/bin/ruby",root);
  snprintf(boot,sizeof(boot),"%s/boot.rb",root);
  char **original=*_NSGetArgv();
  int argc=*_NSGetArgc();
  char **args=calloc(argc+6,sizeof(char *));
  if (args) {
    args[0]=ruby;
    args[1]="--disable=gems,rubyopt";
    args[2]=boot;
    args[3]=getenv("UZUME_EXECUTABLE");
    for (int i=1;i<argc;i++) args[i+3]=original[i];
    unsetenv("UZUME_RUNTIME");
    execv(ruby,args);
  }
  perror("uzume: runtime");
  return 1;
}
