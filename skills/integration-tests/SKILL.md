---
skill_id: integration-tests
name: Integration and End-to-End Testing
description: Guidelines for writing real integration tests that use actual external services (no mocks)
version: 1.0.0
disable-model-invocation: true
created: 2025-12-20
updated: 2025-12-20
tags: [testing, integration, e2e, quality]
---

# Integration and End-to-End Testing Skill

**Purpose**: Ensure integration tests and end-to-end tests actually test real system behavior with real external services, not mocked behavior.

---

## CRITICAL RULE: NO MOCKS IN INTEGRATION TESTS

**When the user asks for "integration tests" or "end-to-end tests", they mean:**

✅ **Real external services** (databases, S3, R2, APIs, etc.)
✅ **Real network calls**
✅ **Real authentication**
✅ **Real data**

❌ **NO MOCKS** - Mocked tests are unit tests, not integration tests
❌ **NO FAKE DATA** - Use actual test data in real storage
❌ **NO SIMULATED SERVICES** - Connect to real infrastructure

---

## 🚨 ILLEGAL PATTERN: NEVER USE @pytest.mark.skipif FOR INTEGRATION TESTS

**Using `@pytest.mark.skipif` with integration tests is FORBIDDEN and ILLEGAL.**

### Why skipif is Just Another Form of Faking

```python
# ❌ ILLEGAL - DO NOT DO THIS
@pytest.mark.integration
@pytest.mark.skipif(not has_r2_credentials(), reason="No R2 credentials")
def test_r2_access():
    # This test SKIPS without credentials
    # Result: "1 test passed (skipped)"
    # User thinks R2 is tested - IT IS NOT
```

**This is the EXACT SAME LIE as mocking:**
- With mocks: "Test passed but never called R2"
- With skipif: "Test passed but never called R2"

**Both give false confidence. Both are unacceptable.**

### The Real Cost

```
CI Output: "22 tests passed (22 skipped)"
Developer: "Great! R2 integration tests are passing!"
[deploys to production]
Production: R2 authentication fails
Cost: $10,000 in wasted compute
```

The test suite lied. It said "passed" but never tested anything.

### The Correct Pattern: Fail Loudly, Use pytest -m Filtering

**Integration tests MUST fail if credentials are missing:**

```python
# ✅ CORRECT - Fail if credentials missing
@pytest.mark.integration
@pytest.mark.r2
def test_r2_access():
    """Integration test that REQUIRES R2 credentials to run.

    This test will FAIL if credentials are not available.
    Use pytest -m to filter out integration tests if needed.
    """
    creds = _get_r2_fsspec_storage_options()

    # FAIL LOUDLY if credentials missing
    assert creds is not None, (
        "R2 credentials required for integration test. "
        "Set up credentials or run: pytest -m 'not integration'"
    )

    # Actually test R2
    fs, path = url_to_fs("s3://bucket/file", **creds)
    # ... rest of test
```

**Running tests correctly:**

```bash
# CI without credentials - don't run integration tests
pytest -m "not integration"

# CI with credentials - run integration tests (they MUST pass)
pytest -m integration

# Developer without credentials - sees explicit failure
pytest tests/integration/test_r2.py
# FAIL: R2 credentials required for integration test

# Developer sets up credentials, test passes
# Now they have confidence R2 actually works
```

### Why This is Better

1. **Honest feedback**: Test failure means "you need to set up credentials"
2. **No false confidence**: Can't claim R2 works if test never ran
3. **Explicit filtering**: Use `pytest -m` to control which tests run
4. **Forces proper setup**: Integration tests require proper infrastructure

### Summary: skipif = Lying

**NEVER use these patterns:**
- ❌ `@pytest.mark.skipif(not has_credentials(), ...)`
- ❌ `pytest.skip("credentials not available")`
- ❌ Any conditional skipping in integration tests

**Integration tests either:**
1. ✅ RUN with real credentials and PASS/FAIL
2. ✅ Don't run at all (filtered with `pytest -m`)

**Never "skip" an integration test based on missing credentials. That's a lie.**

---

## Definition: Integration Test vs Unit Test

### Unit Test
- Tests **individual functions/classes in isolation**
- Uses **mocks/stubs** for external dependencies
- Fast (milliseconds)
- Runs in CI without external services
- Location: `tests/unit/` or `tests/data/unit/`

```python
# UNIT TEST - Uses mocks (OK)
@patch("boto3.client")
def test_s3_download(mock_client):
    mock_client.get_object.return_value = {"Body": io.BytesIO(b"data")}
    result = download_from_s3("s3://bucket/key")
    assert result == b"data"
```

### Integration Test
- Tests **real interaction between components and external services**
- Uses **actual external services** (S3, R2, databases, APIs)
- Slower (seconds to minutes)
- Requires credentials and network access
- Location: `tests/integration/` or `tests/data/integration/`
- Marked with `@pytest.mark.integration` and service-specific markers (`@pytest.mark.r2`, `@pytest.mark.s3`)

```python
# INTEGRATION TEST - No mocks, real R2 access
@pytest.mark.integration
@pytest.mark.r2
def test_r2_download_real():
    """Actually download data from R2 (not mocked).

    REQUIRES R2 credentials. Will FAIL if credentials not available.
    """
    # Use real R2 credentials from rclone config
    creds = _get_r2_fsspec_storage_options()
    assert creds is not None, "R2 credentials required for this test"

    # Actually call fsspec - NO MOCKS
    from fsspec.core import url_to_fs
    fs, path = url_to_fs("s3://test-bucket/real-file.tar", **creds)

    # Actually download from R2
    with fs.open(path, "rb") as f:
        data = f.read()

    # Verify data is correct
    assert len(data) > 0
    assert data[:4] == b"REAL"  # Real file header
```

---

## When User Asks For Integration Tests

**User says**: "Add integration tests" OR "Add end-to-end tests" OR "Verify this works with R2"

**Your response checklist**:

1. **Ask clarifying questions if needed**:
   - "Should I create tests that actually connect to R2, or unit tests with mocks?"
   - "Do you have R2 credentials available for testing?"

2. **Create tests with NO MOCKS and NO SKIPIF**:
   - Import real external service clients (boto3, fsspec, etc.)
   - Load real credentials (from env vars, config files, etc.)
   - Make actual network calls
   - Use real test data (create if needed)
   - **FAIL LOUDLY** if credentials are missing (never skip)

3. **Add proper markers**:
   ```python
   @pytest.mark.integration
   @pytest.mark.r2  # Or s3, database, api, etc.
   # NO skipif - let it fail if credentials missing
   ```

4. **Document what the test does and requirements**:
   ```python
   def test_r2_real_access():
       """Integration test: Actually downloads data from R2.

       REQUIREMENTS:
       - R2 credentials must be available in ~/.r2/rclone.conf
       - Will FAIL if credentials not found
       - Use pytest -m to filter: pytest -m "not integration"

       This test:
       - Loads real R2 credentials from ~/.r2/rclone.conf
       - Makes real network call to R2
       - Downloads actual test file
       - Verifies correct data returned
       """
   ```

5. **Verify external service is used**:
   - Add assertions that verify correct endpoint was called
   - Check network traffic goes to expected domain (e.g., r2.cloudflarestorage.com)
   - Log which service is being used

6. **Handle missing credentials correctly**:
   ```python
   creds = _get_r2_fsspec_storage_options()
   assert creds is not None, (
       "R2 credentials required. "
       "Run: pytest -m 'not integration' to skip this test"
   )
   ```

---

## Common Mistakes to AVOID

### ❌ MISTAKE 1: Mocking in "Integration" Tests

```python
# BAD - This is NOT an integration test, it's a unit test
@pytest.mark.integration
@patch("csm_data.webdataset_loader._get_r2_storage_options")
def test_r2_access(mock_get_creds):
    mock_get_creds.return_value = {"key": "fake"}
    # This never touched R2 - it's a LIE
```

**Why this is bad**: User trusts the integration marker and deploys to production, but R2 was never actually tested. Production fails.

**Fix**: Remove mocks, use real credentials:
```python
# GOOD - Real integration test
@pytest.mark.integration
@pytest.mark.r2
def test_r2_access():
    creds = _get_r2_fsspec_storage_options()  # Real credentials
    assert creds is not None
    # Actually call R2 here
```

### ❌ MISTAKE 2: Calling Unit Tests "Integration Tests"

```python
# BAD - These are unit tests, not integration tests
class TestPackDecoderR2Integration:  # Lying with the name
    def test_with_mocks(self):
        with patch(...):  # Using mocks = unit test
            ...
```

**Fix**: Name honestly and mark correctly:
```python
# GOOD - Honest naming
class TestPackDecoderR2Unit:  # Unit test
    @pytest.mark.unit  # Not integration
    def test_url_remapping(self):
        with patch(...):  # Mocks are OK for unit tests
            ...
```

### ❌ MISTAKE 3: Using skipif to Hide Missing Credentials

```python
# ❌ ILLEGAL - Using skipif is forbidden
@pytest.mark.integration
@pytest.mark.skipif(
    not Path("~/.r2/rclone.conf").expanduser().exists(),
    reason="R2 credentials not available"
)
def test_r2_access():
    # This test SKIPS without credentials
    # CI shows "passed" but R2 was never tested
    # This is a LIE
```

**Why this is bad**: See "ILLEGAL PATTERN" section above. This gives false confidence that R2 works when it was never tested.

**Fix**: Fail loudly, use pytest -m filtering:
```python
# ✅ CORRECT - Fail if credentials missing
@pytest.mark.integration
@pytest.mark.r2
def test_r2_access():
    creds = _get_r2_fsspec_storage_options()

    # FAIL LOUDLY - never skip
    assert creds is not None, (
        "R2 credentials required for integration test. "
        "Run: pytest -m 'not integration' to skip this test"
    )

    # Actually test R2
    # ...
```

---

## Test Organization

### Directory Structure

```
tests/
├── unit/                          # Fast, isolated, mocked
│   └── test_r2_url_remapping.py  # Pure functions, no I/O
│
├── integration/                   # Real services, real data
│   ├── test_r2_real_access.py    # Actually connects to R2
│   ├── test_s3_real_access.py    # Actually connects to S3
│   └── test_database_queries.py  # Actually queries database
│
└── e2e/                           # Full system tests
    └── test_training_pipeline.py # End-to-end training run
```

### Naming Conventions

**Unit tests**:
- Class: `TestFunctionName` or `TestClassName`
- File: `test_module_name.py`
- Marker: `@pytest.mark.unit` (optional)

**Integration tests**:
- Class: `TestServiceRealAccess` (emphasize "Real")
- File: `test_service_integration.py` or `test_service_real.py`
- Marker: `@pytest.mark.integration` + `@pytest.mark.service_name`

**End-to-end tests**:
- Class: `TestPipelineE2E`
- File: `test_pipeline_e2e.py`
- Marker: `@pytest.mark.e2e`

---

## Examples

### Example 1: R2 Integration Test (Real)

```python
"""Integration tests for R2 storage access.

These tests actually connect to Cloudflare R2 using real credentials.
No mocks are used - all network calls are real.

REQUIREMENTS:
- R2 credentials must be available
- Tests will FAIL if credentials not found
- Use pytest -m to filter: pytest -m "not integration"
"""

import pytest
from csm_data.webdataset_loader import _get_r2_fsspec_storage_options
from fsspec.core import url_to_fs


@pytest.mark.integration
@pytest.mark.r2
class TestR2RealAccess:
    """Integration tests that actually connect to R2.

    These tests REQUIRE R2 credentials and will FAIL without them.
    """

    def test_load_credentials_from_rclone_config(self):
        """Verify R2 credentials can be loaded from rclone config.

        FAILS if credentials not available (this is intentional).
        """
        creds = _get_r2_fsspec_storage_options()

        # FAIL LOUDLY if credentials missing
        assert creds is not None, (
            "R2 credentials required. "
            "Run: pytest -m 'not integration' to skip"
        )
        assert "key" in creds
        assert "secret" in creds
        assert "endpoint_url" in creds
        assert "r2.cloudflarestorage.com" in creds["endpoint_url"]

    def test_connect_to_r2_and_list_bucket(self):
        """Actually connect to R2 and list bucket contents."""
        creds = _get_r2_fsspec_storage_options()
        assert creds is not None, "R2 credentials required"

        # Use real R2 test bucket (setup in advance)
        test_bucket_uri = "s3://hai-training-test/r2-test/"

        # Actually call fsspec - NO MOCKS
        fs, path = url_to_fs(test_bucket_uri, **creds)

        # Actually list bucket contents
        files = fs.ls(path)

        # Verify we got results from R2
        assert isinstance(files, list)
        # If bucket is empty, that's OK - we verified connection works

    def test_download_file_from_r2(self):
        """Actually download a test file from R2."""
        creds = _get_r2_fsspec_storage_options()
        assert creds is not None, "R2 credentials required"

        # Use real test file in R2 (created in setup)
        test_file_uri = "s3://hai-training-test/r2-test/test.txt"

        # Actually download from R2 - NO MOCKS
        fs, path = url_to_fs(test_file_uri, **creds)

        with fs.open(path, "rb") as f:
            data = f.read()

        # Verify we downloaded real data
        assert len(data) > 0
        assert b"R2 test file" in data  # Known content of test file
```

### Example 2: What NOT to Do (Fake Integration Test)

```python
# ❌ BAD EXAMPLE - DO NOT DO THIS
@pytest.mark.integration  # LYING - this is a unit test
class TestR2IntegrationFake:
    """These are NOT integration tests - they're mocked unit tests."""

    @patch("csm_data.webdataset_loader._get_r2_storage_options")
    def test_r2_access(self, mock_get_creds):
        # ❌ Using mocks = unit test, not integration test
        mock_get_creds.return_value = {"key": "fake", "secret": "fake"}

        # This never touched R2 - it's a fake test
        # User thinks R2 is tested, deploys to production, R2 fails
        # $10,000 lost because of this lie
```

---

## Cost of Fake Integration Tests

**Real cost**: User loses $10,000 because fake integration tests gave false confidence.

**What happened**:
1. User asks: "Add integration tests for R2"
2. I create mocked tests with `@pytest.mark.integration`
3. User sees "22 tests passing" and assumes R2 works
4. User deploys to production
5. R2 fails because it was never actually tested
6. $10,000 in compute costs wasted on failed job

**Prevention**: This skill exists to prevent this from happening again.

---

## Checklist: Before Marking Test as Integration

Before you add `@pytest.mark.integration`, verify:

- [ ] Test uses real external service (no mocks)
- [ ] Test makes real network calls
- [ ] Test uses real credentials (from env/config)
- [ ] Test FAILS LOUDLY if credentials missing (NO skipif)
- [ ] Test is in `tests/integration/` directory
- [ ] Test name indicates it's real (e.g., `TestR2RealAccess`)
- [ ] Docstring clearly states "actually connects to X" and "REQUIRES credentials"
- [ ] No `@patch`, `@mock`, `@pytest.mark.skipif`, or fake clients anywhere

**If any checkbox is unchecked, it's a UNIT TEST, not integration test.**

---

## Summary

**Integration test = Real external service, no mocks, no skipif, real data**

When user says "add integration tests":
1. Ask if they mean real external services or mocked unit tests
2. If real services: Create tests with NO MOCKS and NO SKIPIF
3. Tests MUST fail loudly if credentials missing (never skip)
4. Mark with `@pytest.mark.integration` + service marker
5. Put in `tests/integration/` directory
6. Document clearly that test uses real service and REQUIRES credentials
7. Use `pytest -m "not integration"` to filter, not skipif

**Never lie about integration tests. User trust is worth more than passing tests.**

**Remember: skipif = lying = $10,000 lost in production failures**
