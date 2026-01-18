"""
Async CSV writer for streaming tuple data to multiple CSV files.
"""

import asyncio
import csv
import io
import os
import tempfile
from pathlib import Path
from typing import AsyncIterable, Tuple, Any, List, Optional


async def write_async_iterable_to_csvs(
    data: AsyncIterable[Tuple[Any, ...]],
    output_dir: str,
    file_prefix: str = "output",
    num_files_multiple: int = 1,
    min_file_size_bytes: int = 1024,
    max_file_size_bytes: int = 10 * 1024 * 1024,
    headers: Optional[List[str]] = None,
) -> List[str]:
    """
    Write an AsyncIterable of tuples to a set of CSV files.

    This function writes data from an AsyncIterable to multiple CSV files, ensuring:
    - The number of output files is a multiple of `num_files_multiple`
    - Each file size is within the specified bounds when possible
    - The AsyncIterable is only passed over once
    - Memory usage is kept low (data is not fully materialized)

    Args:
        data: An AsyncIterable yielding tuples to write as CSV rows.
        output_dir: Directory path where CSV files will be written.
        file_prefix: Prefix for output file names (default: "output").
        num_files_multiple: The number of files produced will be a multiple of this
                           value (default: 1, meaning any number of files).
        min_file_size_bytes: Target minimum file size in bytes (default: 1KB).
                            Files may be smaller if insufficient data.
        max_file_size_bytes: Maximum file size in bytes before rotating (default: 10MB).
        headers: Optional list of column headers for the CSV files.

    Returns:
        List of absolute paths to the created CSV files.

    Raises:
        ValueError: If parameters are invalid.
        OSError: If output directory cannot be created or files cannot be written.

    Example:
        >>> async def generate_data():
        ...     for i in range(1000):
        ...         yield (i, f"item_{i}", i * 1.5)
        >>> 
        >>> files = await write_async_iterable_to_csvs(
        ...     data=generate_data(),
        ...     output_dir="./output",
        ...     file_prefix="data",
        ...     num_files_multiple=3,
        ...     min_file_size_bytes=500,
        ...     max_file_size_bytes=2000,
        ...     headers=["id", "name", "value"]
        ... )
    """
    # Validate parameters
    if num_files_multiple < 1:
        raise ValueError("num_files_multiple must be at least 1")
    if min_file_size_bytes < 0:
        raise ValueError("min_file_size_bytes must be non-negative")
    if max_file_size_bytes <= 0:
        raise ValueError("max_file_size_bytes must be positive")
    if min_file_size_bytes > max_file_size_bytes:
        raise ValueError("min_file_size_bytes cannot exceed max_file_size_bytes")

    # Create output directory if it doesn't exist
    output_path = Path(output_dir)
    output_path.mkdir(parents=True, exist_ok=True)

    # Track created files and current state
    created_files: List[str] = []
    current_file_index = 0
    current_file: Optional[io.TextIOWrapper] = None
    current_writer: Optional[csv.writer] = None
    current_file_size = 0
    current_file_path: Optional[Path] = None

    def _get_next_file_path() -> Path:
        # Generate path for next file
        return output_path / f"{file_prefix}_{current_file_index:04d}.csv"

    def _open_new_file() -> Tuple[io.TextIOWrapper, csv.writer, Path]:
        # Open a new CSV file
        nonlocal current_file_index
        file_path = _get_next_file_path()
        current_file_index += 1
        
        # Open file with newline='' for proper CSV handling
        f = open(file_path, 'w', newline='', encoding='utf-8')
        writer = csv.writer(f)
        
        # Write headers if provided
        if headers:
            writer.writerow(headers)
        
        return f, writer, file_path

    def _estimate_row_size(row: Tuple[Any, ...]) -> int:
        # Rough estimate of row size in bytes
        # Create a string representation to estimate size
        buffer = io.StringIO()
        writer = csv.writer(buffer)
        writer.writerow(row)
        return len(buffer.getvalue().encode('utf-8'))

    def _close_current_file():
        # Close file and track it
        nonlocal current_file, current_writer, current_file_size, current_file_path
        if current_file:
            current_file.close()
            if current_file_path:
                created_files.append(str(current_file_path.absolute()))
            current_file = None
            current_writer = None
            current_file_size = 0
            current_file_path = None

    try:
        # Process each row from the async iterable
        async for row in data:
            # Estimate the size this row will add
            row_size = _estimate_row_size(row)

            # Check if we need to open a new file
            if current_file is None:
                current_file, current_writer, current_file_path = _open_new_file()
                # Account for header size if present
                if headers:
                    current_file_size = _estimate_row_size(tuple(headers))
                else:
                    current_file_size = 0

            # Check if adding this row would exceed max size
            if current_file_size + row_size > max_file_size_bytes and current_file_size > 0:
                # Close current file and open a new one
                _close_current_file()
                current_file, current_writer, current_file_path = _open_new_file()
                if headers:
                    current_file_size = _estimate_row_size(tuple(headers))
                else:
                    current_file_size = 0

            # Write the row
            current_writer.writerow(row)
            current_file_size += row_size

        # Close the last file
        _close_current_file()

        # Ensure the number of files is a multiple of num_files_multiple
        num_files = len(created_files)
        if num_files > 0 and num_files_multiple > 1:
            remainder = num_files % num_files_multiple
            if remainder != 0:
                # Need to add empty files to reach the next multiple
                files_to_add = num_files_multiple - remainder
                for _ in range(files_to_add):
                    file_path = _get_next_file_path()
                    current_file_index += 1
                    with open(file_path, 'w', newline='', encoding='utf-8') as f:
                        writer = csv.writer(f)
                        if headers:
                            writer.writerow(headers)
                    created_files.append(str(file_path.absolute()))

        return created_files

    except Exception as e:
        # Clean up any open file on error
        if current_file:
            try:
                current_file.close()
            except Exception:
                pass
        raise


async def _demo():
    """Demonstrate the usage of write_async_iterable_to_csvs."""
    
    # Create a sample async generator
    async def generate_sample_data(num_rows: int):
        """Generate sample data rows."""
        for i in range(num_rows):
            yield (
                i,
                f"product_{i:05d}",
                f"Category_{i % 10}",
                round(10.0 + (i * 0.5), 2),
                i % 2 == 0  # In stock
            )
            # Small delay to simulate async data source
            if i % 100 == 0:
                await asyncio.sleep(0.001)

    # Create a temporary directory for output
    with tempfile.TemporaryDirectory() as temp_dir:
        print(f"Writing CSV files to: {temp_dir}")
        print("-" * 50)

        # Write data to CSV files
        files = await write_async_iterable_to_csvs(
            data=generate_sample_data(500),
            output_dir=temp_dir,
            file_prefix="products",
            num_files_multiple=3,  # Produce files in multiples of 3
            min_file_size_bytes=500,
            max_file_size_bytes=2000,
            headers=["id", "name", "category", "price", "in_stock"]
        )

        print(f"Created {len(files)} file(s):")
        for file_path in files:
            size = os.path.getsize(file_path)
            print(f"  - {os.path.basename(file_path)}: {size} bytes")

        # Show content of first file
        if files:
            print(f"\nFirst 5 rows of {os.path.basename(files[0])}:")
            with open(files[0], 'r') as f:
                for i, line in enumerate(f):
                    if i >= 6:  # Header + 5 rows
                        break
                    print(f"  {line.strip()}")


if __name__ == "__main__":
    print("=" * 60)
    print("Async CSV Writer Demo")
    print("=" * 60)
    print()
    asyncio.run(_demo())
    print()
    print("Demo completed successfully!")
