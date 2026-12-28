use bytemuck::NoUninit;
use std::marker::PhantomData;
use wgpu::util::StagingBelt;
use wgpu::{
    BindingResource, Buffer, BufferDescriptor, BufferSize, BufferSlice, BufferUsages,
    COPY_BUFFER_ALIGNMENT, CommandEncoder, Device,
};

/// A GPU buffer that holds a single `T`, or several if `T` is a slice.
pub struct TypedBuffer<T: ?Sized> {
    buffer: Buffer,
    _data: PhantomData<T>,
}

impl<T: NoUninit> TypedBuffer<T> {
    const SIZE: BufferSize = {
        let size = size_of::<T>() as u64;
        assert!(
            size.is_multiple_of(COPY_BUFFER_ALIGNMENT),
            "the size of `T` must be a multiple of `COPY_BUFFER_ALIGNMENT`"
        );

        BufferSize::new(size).expect("`T` must not be zero-sized")
    };

    pub fn new(device: &Device, usage: BufferUsages) -> Self {
        Self {
            buffer: device.create_buffer(&BufferDescriptor {
                label: None,
                size: Self::SIZE.get(),
                usage: usage | BufferUsages::COPY_DST,
                mapped_at_creation: false,
            }),
            _data: PhantomData,
        }
    }

    pub fn write(&self, staging_belt: &mut StagingBelt, encoder: &mut CommandEncoder, value: &T) {
        staging_belt
            .write_buffer(encoder, &self.buffer, 0, Self::SIZE)
            .copy_from_slice(bytemuck::bytes_of(value));
    }

    pub fn size(&self) -> BufferSize {
        Self::SIZE
    }
}

impl<T: NoUninit> TypedBuffer<[T]> {
    pub fn with_capacity(
        device: &Device,
        label: Option<&str>,
        capacity: u64,
        usage: BufferUsages,
    ) -> Self {
        Self {
            buffer: device.create_buffer(&BufferDescriptor {
                label,
                size: TypedBuffer::<T>::SIZE.get() * capacity,
                usage: usage | BufferUsages::COPY_DST,
                mapped_at_creation: false,
            }),
            _data: PhantomData,
        }
    }

    /// The number of `T`s that fit into the buffer.
    pub fn capacity(&self) -> u64 {
        self.buffer.size() / TypedBuffer::<T>::SIZE
    }

    pub fn write_slice(
        &self,
        staging_belt: &mut StagingBelt,
        encoder: &mut CommandEncoder,
        values: &[T],
    ) {
        if let Some(size) = BufferSize::new(size_of_val(values) as u64) {
            staging_belt
                .write_buffer(encoder, &self.buffer, 0, size)
                .copy_from_slice(bytemuck::cast_slice(values));
        }
    }
}

impl<T: ?Sized> TypedBuffer<T> {
    pub fn as_entire_binding(&self) -> BindingResource<'_> {
        self.buffer.as_entire_binding()
    }

    pub fn as_entire_slice(&self) -> BufferSlice<'_> {
        self.buffer.slice(..)
    }
}
