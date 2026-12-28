//
//  Examples.swift
//  Unix C Playground
//
//  Starter programs that show what the playground can run.
//

import Foundation

struct Example: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let code: String
}

enum Examples {
    static let all: [Example] = [
        Example(name: "Hello, World", code: """
        #include <stdio.h>

        int main()
        {
            printf("Hello, World!\\n");
            return 0;
        }
        """),

        Example(name: "Read input with scanf", code: """
        #include <stdio.h>

        /* Type your input in the stdin field under the console, then Run. */

        int main()
        {
            char name[64];
            int a;
            int b;

            printf("What is your name? ");
            scanf("%63s", name);
            printf("Hello, %s!\\n", name);

            printf("Give me two numbers: ");
            scanf("%d %d", &a, &b);
            printf("%d + %d = %d\\n", a, b, a + b);
            printf("%d * %d = %d\\n", a, b, a * b);
            return 0;
        }
        """),

        Example(name: "File I/O with stdio", code: """
        #include <stdio.h>

        int main()
        {
            FILE *out;
            FILE *in;
            char line[256];

            out = fopen("out.txt", "w");
            if (out == NULL)
            {
                perror("fopen");
                return 1;
            }

            fprintf(out, "written by a C program on iOS\\n");
            fclose(out);

            in = fopen("out.txt", "r");
            if (in == NULL)
            {
                perror("fopen");
                return 1;
            }

            while (fgets(line, sizeof(line), in) != NULL)
                printf("read back: %s", line);

            fclose(in);
            return 0;
        }
        """),

        Example(name: "Unix syscalls: open/read/write", code: """
        #include <stdio.h>
        #include <string.h>
        #include <fcntl.h>
        #include <unistd.h>

        int main()
        {
            char text[64];
            char buf[64];
            int fd;
            int n;

            strcpy(text, "hello from write(2)\\n");

            fd = open("data.txt", O_WRONLY | O_CREAT | O_TRUNC);
            if (fd < 0)
            {
                perror("open");
                return 1;
            }
            write(fd, text, strlen(text));
            close(fd);

            fd = open("data.txt", O_RDONLY);
            if (fd < 0)
            {
                perror("open");
                return 1;
            }
            n = read(fd, buf, sizeof(buf) - 1);
            buf[n] = '\\0';
            printf("read %d bytes: %s", n, buf);
            close(fd);

            /* lseek back to the start and read again */
            fd = open("data.txt", O_RDONLY);
            lseek(fd, 6, SEEK_SET);
            n = read(fd, buf, sizeof(buf) - 1);
            buf[n] = '\\0';
            printf("from offset 6: %s", buf);
            close(fd);
            return 0;
        }
        """),

        Example(name: "List a directory", code: """
        #include <stdio.h>
        #include <dirent.h>

        int main()
        {
            DIR *dir = opendir(".");
            struct dirent *entry;
            int count = 0;

            if (dir == NULL)
            {
                perror("opendir");
                return 1;
            }

            while ((entry = readdir(dir)) != NULL)
            {
                printf("%s\\n", entry->d_name);
                count++;
            }

            closedir(dir);
            printf("--- %d entries\\n", count);
            return 0;
        }
        """),

        Example(name: "Disk inventory", code: """
        #include <stdio.h>
        #include <string.h>
        #include <dirent.h>
        #include <sys/stat.h>

        void inventory(char *path, int depth)
        {
            DIR *dir;
            struct dirent *entry;
            struct stat info;
            char fullPath[512];
            int i;

            dir = opendir(path);
            if (dir == NULL)
                return;

            while ((entry = readdir(dir)) != NULL)
            {
                if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0)
                    continue;

                snprintf(fullPath, sizeof(fullPath), "%s/%s", path, entry->d_name);
                if (stat(fullPath, &info) != 0)
                    continue;

                for (i = 0; i < depth; i++)
                    printf("  ");

                if (entry->d_type == DT_DIR || (info.st_mode & S_IFMT) == S_IFDIR)
                {
                    printf("%s/  [directory]\\n", entry->d_name);
                    inventory(fullPath, depth + 1);
                }
                else
                    printf("%-24s %ld bytes\\n", entry->d_name, info.st_size);
            }

            closedir(dir);
        }

        int main()
        {
            printf("Sandbox disk inventory\\n----------------------\\n");
            inventory(".", 0);
            return 0;
        }
        """),

        Example(name: "Sieve of Eratosthenes", code: """
        #include <stdio.h>

        #define LIMIT 100

        int main()
        {
            int isComposite[LIMIT];
            int i;
            int j;
            int count = 0;

            for (i = 0; i < LIMIT; i++)
                isComposite[i] = 0;

            for (i = 2; i < LIMIT; i++)
            {
                if (isComposite[i])
                    continue;

                printf("%d ", i);
                count++;

                for (j = i * 2; j < LIMIT; j += i)
                    isComposite[j] = 1;
            }

            printf("\\n%d primes below %d\\n", count, LIMIT);
            return 0;
        }
        """),

        Example(name: "Pointers & structs", code: """
        #include <stdio.h>
        #include <stdlib.h>
        #include <string.h>

        struct Player
        {
            char name[32];
            int score;
        };

        int main()
        {
            struct Player p;
            struct Player *ptr;
            int *scores;
            int total = 0;
            int i;

            strcpy(p.name, "Ada");
            p.score = 95;

            ptr = &p;
            printf("%s scored %d points\\n", ptr->name, ptr->score);

            scores = malloc(3 * sizeof(int));
            if (scores == NULL)
                return 1;

            scores[0] = 7;
            scores[1] = 42;
            scores[2] = 1337;

            for (i = 0; i < 3; i++)
                total += scores[i];

            printf("total score: %d\\n", total);
            free(scores);
            return 0;
        }
        """),
    ]

    static let welcome = all[0].code
}
