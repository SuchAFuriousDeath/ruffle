use wgpu::util::StagingBelt;
use wgpu::{Buffer, BufferAddress, BufferSize, COPY_BUFFER_ALIGNMENT, CommandEncoder};

pub trait StagingBeltExt {
    /// Like [`StagingBelt::write_buffer`], but takes the data to write, and logs
    /// an error instead of panicking if the staging buffer isn't mapped.
    ///
    /// On WebGPU, that happens when the device is lost. The browser may only
    /// report the loss later, so it can't be checked for upfront.
    fn write(
        &mut self,
        encoder: &mut CommandEncoder,
        target: &Buffer,
        offset: BufferAddress,
        data: &[u8],
    );
}

impl StagingBeltExt for StagingBelt {
    fn write(
        &mut self,
        encoder: &mut CommandEncoder,
        target: &Buffer,
        offset: BufferAddress,
        data: &[u8],
    ) {
        let Some(size) = BufferSize::new(data.len() as u64) else {
            // skip zero-sized writes
            return;
        };

        let alignment = const { BufferSize::new(COPY_BUFFER_ALIGNMENT).unwrap() };
        let staging = self.allocate(size, alignment);

        match staging.get_mapped_range_mut() {
            Ok(mut view) => view.copy_from_slice(data),
            Err(error) => {
                tracing::error!("Couldn't write to a staging buffer: {error}");

                return;
            }
        }

        encoder.copy_buffer_to_buffer(
            staging.buffer(),
            staging.offset(),
            target,
            offset,
            size.get(),
        );
    }
}
