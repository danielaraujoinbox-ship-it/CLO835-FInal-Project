
#!/bin/bash
set -e

# Student ID supplied by bootstrap.sh or terminal
: "${STUDENT_ID:?STUDENT_ID must be set}"

# Print table headings
printf "%-12s %-10s %-10s %-10s\n" "Developer" "Tenant A" "Tenant B" "Tenant C"

# Test each developer
for t in a b c; do
    SOURCE_NS="tenant-${STUDENT_ID}-${t}"
    USER="system:serviceaccount:${SOURCE_NS}:dev-${t}"

    printf "%-12s" "dev-${t}"

    # Test access to each namespace
    for target in a b c; do
        TARGET_NS="tenant-${STUDENT_ID}-${target}"

        RESULT=$(kubectl auth can-i get secrets \   
            -n "$TARGET_NS" --as="$USER" 2>&1) || true

        if [[ "$RESULT" != "yes" && "$RESULT" != "no" ]]; then
            echo "Authorization check failed: $RESULT" >&2
            exit 1
        fi

        printf " %-10s" "$RESULT"
    done

    printf "\n"
done