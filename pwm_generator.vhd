library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity pwm_generator is
    Port (
        clk : in STD_LOGIC;        -- Sistem saati (100 MHz)
        reset : in STD_LOGIC;
        duty_cycle : in INTEGER range 0 to 100; -- %0 ile %100 arasý hýz
        pwm_out : out STD_LOGIC
    );
end pwm_generator;

architecture Behavioral of pwm_generator is
    -- PWM Frekansý Ayarý: 100 MHz saatte, 20 kHz PWM için sayaç limiti
    -- 100.000.000 / 20.000 = 5000 adým.
    -- %1 hassasiyet için 100 parçaya bölersek her parça 50 clock cycle sürer.
    constant PWM_LIMIT : integer := 5000; 
    signal counter : integer range 0 to PWM_LIMIT := 0;
begin

    process(clk, reset)
    begin
        if reset = '1' then
            counter <= 0;
            pwm_out <= '0';
        elsif rising_edge(clk) then
            -- Sayacý artýr
            if counter < PWM_LIMIT - 1 then
                counter <= counter + 1;
            else
                counter <= 0;
            end if;

            -- PWM Karþýlaþtýrmasý
            -- duty_cycle * 50 formülü, 0-100 giriþini 0-5000 sayacýna oranlar.
            if counter < (duty_cycle * 50) then
                pwm_out <= '1';
            else
                pwm_out <= '0';
            end if;
        end if;
    end process;

end Behavioral;