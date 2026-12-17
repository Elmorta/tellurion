# source entorno.sh  -> deja Rust y MinGW de E:\rust en el PATH de esta terminal
# (solo en la compu donde Rust vive en E:\rust; en otra, con Rust y MinGW en el PATH alcanza)
if [ -d /e/rust ]; then
  export RUSTUP_HOME='E:\rust\rustup' CARGO_HOME='E:\rust\cargo'
  export PATH="/e/rust/mingw64/bin:/e/rust/cargo/bin:$PATH"
fi
