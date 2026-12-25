// SihOS Welcome - binary tipis, logikanya di lib.rs
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]
fn main() { sihos_welcome_lib::run() }
