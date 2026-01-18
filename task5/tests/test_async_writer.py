"""Tests for async_writer module."""

import asyncio
import csv
import os
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Tuple, Any

# Add parent directory to path for imports
sys.path.insert(0, str(Path(__file__).parent.parent))
from async_writer import write_async_iterable_to_csvs


class TestAsyncWriter(unittest.TestCase):
    """Test cases for write_async_iterable_to_csvs function."""

    def setUp(self):
        """Set up test fixtures."""
        self.temp_dir = tempfile.mkdtemp()

    def tearDown(self):
        """Clean up test fixtures."""
        import shutil
        shutil.rmtree(self.temp_dir, ignore_errors=True)

    def _run_async(self, coro):
        """Helper to run async functions in tests."""
        return asyncio.get_event_loop().run_until_complete(coro)

    async def _generate_data(self, num_rows: int):
        """Generate sample test data."""
        for i in range(num_rows):
            yield (i, f"item_{i}", i * 1.5)

    async def _generate_large_rows(self, num_rows: int, row_size: int = 100):
        """Generate rows with predictable size."""
        padding = "x" * row_size
        for i in range(num_rows):
            yield (i, padding)



    def test_basic_write(self):
        """Test basic write functionality with simple data."""
        async def run_test():
            files = await write_async_iterable_to_csvs(
                data=self._generate_data(10),
                output_dir=self.temp_dir,
                file_prefix="test",
            )
            self.assertGreater(len(files), 0)
            self.assertTrue(all(os.path.exists(f) for f in files))

            # Verify CSV content
            with open(files[0], 'r') as f:
                reader = csv.reader(f)
                rows = list(reader)
                self.assertGreater(len(rows), 0)

        self._run_async(run_test())

    def test_with_headers(self):
        """Test that headers are written correctly."""
        async def run_test():
            headers = ["id", "name", "value"]
            files = await write_async_iterable_to_csvs(
                data=self._generate_data(5),
                output_dir=self.temp_dir,
                headers=headers,
            )

            # Verify headers in first file
            with open(files[0], 'r') as f:
                reader = csv.reader(f)
                first_row = next(reader)
                self.assertEqual(first_row, headers)

        self._run_async(run_test())

    def test_empty_iterable(self):
        """Test handling of empty AsyncIterable."""
        async def empty_gen():
            return
            yield  # Makes this a generator

        async def run_test():
            files = await write_async_iterable_to_csvs(
                data=empty_gen(),
                output_dir=self.temp_dir,
            )
            self.assertEqual(len(files), 0)

        self._run_async(run_test())



    def test_num_files_multiple(self):
        """Test that file count is a multiple of num_files_multiple."""
        async def run_test():
            # Generate enough data for potentially 2 files
            files = await write_async_iterable_to_csvs(
                data=self._generate_data(100),
                output_dir=self.temp_dir,
                num_files_multiple=3,
                min_file_size_bytes=0,
                max_file_size_bytes=500,  # Force multiple files
            )

            # File count should be multiple of 3
            self.assertEqual(len(files) % 3, 0)
            self.assertGreater(len(files), 0)

        self._run_async(run_test())

    def test_num_files_multiple_of_5(self):
        """Test file count multiple of 5."""
        async def run_test():
            files = await write_async_iterable_to_csvs(
                data=self._generate_data(200),
                output_dir=self.temp_dir,
                num_files_multiple=5,
                min_file_size_bytes=0,
                max_file_size_bytes=200,
            )

            self.assertEqual(len(files) % 5, 0)

        self._run_async(run_test())



    def test_max_file_size_respected(self):
        """Test that files don't significantly exceed max_file_size_bytes."""
        async def run_test():
            max_size = 1000
            files = await write_async_iterable_to_csvs(
                data=self._generate_large_rows(100, row_size=50),
                output_dir=self.temp_dir,
                min_file_size_bytes=0,
                max_file_size_bytes=max_size,
            )

            for f in files:
                size = os.path.getsize(f)
                # Allow some tolerance for the last row
                self.assertLess(size, max_size * 1.5)

        self._run_async(run_test())

    def test_multiple_files_created_for_large_data(self):
        """Test that multiple files are created when data exceeds max size."""
        async def run_test():
            files = await write_async_iterable_to_csvs(
                data=self._generate_large_rows(50, row_size=100),
                output_dir=self.temp_dir,
                min_file_size_bytes=0,
                max_file_size_bytes=500,
            )

            # Should create multiple files
            self.assertGreater(len(files), 1)

        self._run_async(run_test())



    def test_invalid_num_files_multiple(self):
        """Test that invalid num_files_multiple raises ValueError."""
        async def run_test():
            with self.assertRaises(ValueError):
                await write_async_iterable_to_csvs(
                    data=self._generate_data(5),
                    output_dir=self.temp_dir,
                    num_files_multiple=0,
                )

        self._run_async(run_test())

    def test_negative_min_size(self):
        """Test that negative min_file_size_bytes raises ValueError."""
        async def run_test():
            with self.assertRaises(ValueError):
                await write_async_iterable_to_csvs(
                    data=self._generate_data(5),
                    output_dir=self.temp_dir,
                    min_file_size_bytes=-1,
                )

        self._run_async(run_test())

    def test_min_exceeds_max(self):
        """Test that min > max file size raises ValueError."""
        async def run_test():
            with self.assertRaises(ValueError):
                await write_async_iterable_to_csvs(
                    data=self._generate_data(5),
                    output_dir=self.temp_dir,
                    min_file_size_bytes=1000,
                    max_file_size_bytes=500,
                )

        self._run_async(run_test())



    def test_creates_output_directory(self):
        """Test that output directory is created if it doesn't exist."""
        async def run_test():
            new_dir = os.path.join(self.temp_dir, "new", "nested", "dir")
            files = await write_async_iterable_to_csvs(
                data=self._generate_data(5),
                output_dir=new_dir,
            )

            self.assertTrue(os.path.exists(new_dir))
            self.assertGreater(len(files), 0)

        self._run_async(run_test())



    def test_all_data_written(self):
        """Test that all data from the iterable is written to files."""
        async def run_test():
            num_rows = 100
            files = await write_async_iterable_to_csvs(
                data=self._generate_data(num_rows),
                output_dir=self.temp_dir,
                min_file_size_bytes=0,
                max_file_size_bytes=500,
            )

            # Count total rows across all files
            total_rows = 0
            for f in files:
                with open(f, 'r') as csvfile:
                    total_rows += sum(1 for _ in csv.reader(csvfile))

            self.assertEqual(total_rows, num_rows)

        self._run_async(run_test())

    def test_data_order_preserved(self):
        """Test that data order is preserved in output files."""
        async def run_test():
            num_rows = 50
            files = await write_async_iterable_to_csvs(
                data=self._generate_data(num_rows),
                output_dir=self.temp_dir,
            )

            # Read all rows and check order
            all_ids = []
            for f in files:
                with open(f, 'r') as csvfile:
                    for row in csv.reader(csvfile):
                        if row:  # Skip empty rows
                            all_ids.append(int(row[0]))

            expected = list(range(num_rows))
            self.assertEqual(all_ids, expected)

        self._run_async(run_test())



    def test_file_prefix(self):
        """Test that files use the specified prefix."""
        async def run_test():
            prefix = "myprefix"
            files = await write_async_iterable_to_csvs(
                data=self._generate_data(5),
                output_dir=self.temp_dir,
                file_prefix=prefix,
            )

            for f in files:
                self.assertTrue(os.path.basename(f).startswith(prefix))

        self._run_async(run_test())

    def test_file_numbering(self):
        """Test that files are numbered sequentially."""
        async def run_test():
            files = await write_async_iterable_to_csvs(
                data=self._generate_large_rows(100, row_size=50),
                output_dir=self.temp_dir,
                min_file_size_bytes=0,
                max_file_size_bytes=500,
            )

            # Extract file numbers
            numbers = []
            for f in files:
                basename = os.path.basename(f)
                num = int(basename.split('_')[-1].replace('.csv', ''))
                numbers.append(num)

            # Should be sequential starting from 0
            expected = list(range(len(files)))
            self.assertEqual(numbers, expected)

        self._run_async(run_test())


class TestAsyncWriterAsync(unittest.IsolatedAsyncioTestCase):
    """Async test cases using IsolatedAsyncioTestCase (Python 3.8+)."""

    async def asyncSetUp(self):
        """Set up test fixtures."""
        self.temp_dir = tempfile.mkdtemp()

    async def asyncTearDown(self):
        """Clean up test fixtures."""
        import shutil
        shutil.rmtree(self.temp_dir, ignore_errors=True)

    async def _generate_data(self, num_rows: int):
        """Generate sample test data asynchronously."""
        for i in range(num_rows):
            yield (i, f"item_{i}", i * 1.5)
            if i % 10 == 0:
                await asyncio.sleep(0)  # Yield control

    async def test_async_iteration(self):
        """Test that async iteration works correctly."""
        files = await write_async_iterable_to_csvs(
            data=self._generate_data(50),
            output_dir=self.temp_dir,
        )

        self.assertGreater(len(files), 0)

        # Verify data was written
        with open(files[0], 'r') as f:
            reader = csv.reader(f)
            rows = list(reader)
            self.assertGreater(len(rows), 0)

    async def test_concurrent_writes(self):
        """Test that multiple concurrent writes work correctly."""
        # Create separate directories for each concurrent write
        tasks = []
        for i in range(3):
            output = os.path.join(self.temp_dir, f"concurrent_{i}")
            tasks.append(
                write_async_iterable_to_csvs(
                    data=self._generate_data(20),
                    output_dir=output,
                    file_prefix=f"file_{i}",
                )
            )

        results = await asyncio.gather(*tasks)

        # All should complete successfully
        for result in results:
            self.assertGreater(len(result), 0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
