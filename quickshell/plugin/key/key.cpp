// umbra-key <switcher|screenshot> <word>: a key from niri to the shell, through the FIFO it listens to (../keypipe.h). When it
// doesn't listen, `qs ipc` gets the word instead, which takes about a tenth of a second.
#include <cstdio>
#include <cstdlib>
#include <fcntl.h>
#include <string>
#include <sys/stat.h>
#include <unistd.h>

int main(int n, char **a)
{
    if (n != 3) { fputs("umbra-key <switcher|screenshot> <word>\n", stderr); return 2; }
    const char *run = getenv("XDG_RUNTIME_DIR"), *home = getenv("HOME"); const std::string to = a[1], word = std::string(a[2]) + "\n";
    if (run && to.find('/') == std::string::npos) {
        // without waiting: this fails at once when nobody reads
        const int f = open((std::string(run) + "/umbra-" + to).c_str(), O_WRONLY | O_NONBLOCK | O_CLOEXEC); struct stat s;
        if (f >= 0 && !fstat(f, &s) && S_ISFIFO(s.st_mode) && write(f, word.data(), word.size()) == ssize_t(word.size())) return 0;
        if (f >= 0) close(f);
    }
    const std::string umbra = std::string(home ? home : "") + "/.config/scripts/umbra";
    execl(umbra.c_str(), umbra.c_str(), "ipc", a[1], a[2], nullptr); perror("umbra-key"); return 1;
}
