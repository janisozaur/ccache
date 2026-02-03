SUITE_msvc_zi_PROBE() {
    return 0
}

SUITE_msvc_zi_SETUP() {
    # We want to use our fake cl.sh for all tests in this suite
    cat <<EOF >cl.sh
#!/bin/bash
output_obj=""
output_pdb=""
preprocess_only=false
output_preprocessed=""

for arg in "\$@"; do
    case "\$arg" in
        /Fo*) output_obj="\${arg:3}" ;;
        -Fo*) output_obj="\${arg:3}" ;;
        /Fd*) output_pdb="\${arg:3}" ;;
        -Fd*) output_pdb="\${arg:3}" ;;
        /P) preprocess_only=true ;;
        -P) preprocess_only=true ;;
        /Fi*) output_preprocessed="\${arg:3}" ;;
        -Fi*) output_preprocessed="\${arg:3}" ;;
        *) ;;
    esac
done

if \$preprocess_only; then
    if [ -n "\$output_preprocessed" ]; then
        echo "preprocessed content" > "\$output_preprocessed"
    else
        echo "preprocessed content"
    fi
    exit 0
fi

if [ -n "\$output_obj" ]; then
    mkdir -p "\$(dirname "\$output_obj")"
    echo "obj content" > "\$output_obj"
fi

if [ -n "\$output_pdb" ]; then
    mkdir -p "\$(dirname "\$output_pdb")"
    echo "pdb content" > "\$output_pdb"
fi
exit 0
EOF
    chmod +x cl.sh

    export COMPILER="\$PWD/cl.sh"
    # Ensure ccache recognizes it as MSVC
    export CCACHE_COMPILERTYPE=msvc
    # Direct mode is often easier to test
    export CCACHE_DIRECT=1

    echo "int main() {}" > test.c
}

SUITE_msvc_zi() {
    TEST "Basic /Zi with /Fd and /d1trimfile" <<EOF
\$CCACHE_COMPILE -c test.c /Zi /Fdtest.pdb /d1trimfile:\$PWD /Fotest.obj
expect_stat 'cache miss' 1
if [ ! -f test.obj ]; then fail "test.obj missing"; fi
if [ ! -f test.pdb ]; then fail "test.pdb missing"; fi

rm test.obj test.pdb
\$CCACHE_COMPILE -c test.c /Zi /Fdtest.pdb /d1trimfile:\$PWD /Fotest.obj
expect_stat 'direct cache hit' 1
if [ ! -f test.obj ]; then fail "test.obj missing (hit)"; fi
if [ ! -f test.pdb ]; then fail "test.pdb missing (hit)"; fi
EOF

    TEST "Different PDB name is a miss" <<EOF
\$CCACHE_COMPILE -c test.c /Zi /Fdtest.pdb /d1trimfile:\$PWD /Fotest.obj
expect_stat 'cache miss' 1
rm test.obj test.pdb
\$CCACHE_COMPILE -c test.c /Zi /Fdtest2.pdb /d1trimfile:\$PWD /Fotest.obj
expect_stat 'cache miss' 2
EOF

    TEST "Missing /d1trimfile is uncacheable" <<EOF
\$CCACHE_COMPILE -c test.c /Zi /Fdtest.pdb /Fotest.obj
expect_stat 'unsupported compiler option' 1
EOF

    TEST "Strict prefix check" <<EOF
# PDB path is \$PWD/test.pdb. If we use a prefix that doesn't match, it should fail.
\$CCACHE_COMPILE -c test.c /Zi /Fdtest.pdb /d1trimfile:/wrong/path /Fotest.obj
expect_stat 'unsupported compiler option' 1
EOF

    TEST "Relocation with /d1trimfile" <<EOF
mkdir dir1 dir2
echo "int main() {}" > dir1/test.c
echo "int main() {}" > dir2/test.c
export CCACHE_BASEDIR=\$PWD
export CCACHE_NOHASHDIR=1

cd dir1
\$CCACHE_COMPILE -c test.c /Zi /Fdtest.pdb /d1trimfile:\$PWD /Fotest.obj
expect_stat 'cache miss' 1
cd ..

cd dir2
\$CCACHE_COMPILE -c test.c /Zi /Fdtest.pdb /d1trimfile:\$PWD /Fotest.obj
expect_stat 'direct cache hit' 1
cd ..
EOF

    TEST "Absolute /Fd path" <<EOF
local absolute_pdb="\$PWD/test.pdb"
\$CCACHE_COMPILE -c test.c /Zi /Fd"\$absolute_pdb" /d1trimfile:"\$PWD" /Fotest.obj
expect_stat 'cache miss' 1
[ -f test.pdb ]
EOF
}
