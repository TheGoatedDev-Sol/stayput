//! Test program, not for real use. It holds a Meteora DAMM v2 position in an address that only this
//! program can sign for, to check that the position can be locked and its fees collected.
//!
//! Accounts: the Meteora program, then the accounts of the Meteora instruction in order.
use solana_program::{
    account_info::AccountInfo, declare_id, entrypoint, entrypoint::ProgramResult,
    instruction::{AccountMeta, Instruction}, program::invoke_signed, program_error::ProgramError, pubkey::Pubkey,
};
mod meteora { super::declare_id!("cpamdpZCGKUy5JxQXB4dcpGPiikHawvSWAd6mEn1sGG"); }

const PERMANENT_LOCK_POSITION: [u8; 8] = [165, 176, 125, 6, 231, 171, 186, 213];
const CLAIM_POSITION_FEE: [u8; 8] = [180, 38, 154, 17, 133, 33, 162, 211];
const REMOVE_ALL_LIQUIDITY: [u8; 8] = [10, 51, 61, 35, 112, 105, 24, 85];

entrypoint!(process);
fn process(id: &Pubkey, accounts: &[AccountInfo], input: &[u8]) -> ProgramResult {
    let (target, rest) = accounts.split_first().ok_or(ProgramError::NotEnoughAccountKeys)?;
    if *target.key != meteora::ID { return Err(ProgramError::IncorrectProgramId); }
    let (tag, args) = input.split_first().ok_or(ProgramError::InvalidInstructionData)?;
    // Anyone may call these. The caller chooses nothing that matters.
    let (name, pool_at) = match tag {
        0 => (PERMANENT_LOCK_POSITION, 0),
        1 => (CLAIM_POSITION_FEE, 1),
        2 => (REMOVE_ALL_LIQUIDITY, 1), // Only here to show that locked liquidity can't come out.
        _ => return Err(ProgramError::InvalidInstructionData),
    };
    let pool = rest.get(pool_at).ok_or(ProgramError::NotEnoughAccountKeys)?;
    let (vault, bump) = Pubkey::find_program_address(&[b"vault", pool.key.as_ref()], id);
    if *tag != 0 {
        // Money may only go to token accounts owned by the vault.
        for account in rest.get(3..5).ok_or(ProgramError::NotEnoughAccountKeys)? {
            if account.try_borrow_data()?.get(32..64) != Some(vault.as_ref()) { return Err(ProgramError::IllegalOwner); }
        }
    }
    let metas = rest.iter().map(|a| AccountMeta {
        pubkey: *a.key, is_signer: a.is_signer || *a.key == vault, is_writable: a.is_writable,
    }).collect();
    let data = [&name[..], args].concat();
    invoke_signed(&Instruction { program_id: meteora::ID, accounts: metas, data }, accounts,
        &[&[b"vault", pool.key.as_ref(), &[bump]]])
}
